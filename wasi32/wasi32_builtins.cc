// Register statically linked dldfcn modules and in-process WASI file/archive
// builtins for single-threaded wasm32-wasip1 (zero dlopen, zero system()).
#include <octave/oct.h>
#include <octave/interpreter.h>
#include <octave/oct-shlib.h>
#include <octave/ov-builtin.h>
#include <octave/symtab.h>

#include <zlib.h>

#include <cctype>
#include <cerrno>
#include <cstdint>
#include <cstdio>
#include <cstring>
#include <dirent.h>
#include <limits>
#include <string>
#include <sys/stat.h>
#include <unistd.h>
#include <vector>

extern "C" {
octave_function *G__glpk__(const octave::dynamic_library &shl, bool relative);
octave_function *Gconvhulln(const octave::dynamic_library &shl, bool relative);
octave_function *G__delaunayn__(const octave::dynamic_library &shl, bool relative);
octave_function *G__voronoi__(const octave::dynamic_library &shl, bool relative);
octave_function *Gfftw(const octave::dynamic_library &shl, bool relative);
octave_function *Ggzip(const octave::dynamic_library &shl, bool relative);
octave_function *Gbzip2(const octave::dynamic_library &shl, bool relative);
}

namespace {

constexpr size_t kTarBlockSize = 512;
constexpr size_t kIoBufSize = 16384;
constexpr uint64_t kMaxLongName = 65536;

std::string strip_trailing_slashes(std::string s) {
  while (s.size() > 1 && s.back() == '/') {
    s.pop_back();
  }
  return s;
}

std::string join_path(const std::string &a, const std::string &b) {
  if (a.empty()) {
    return b;
  }
  if (b.empty()) {
    return a;
  }
  if (a.back() == '/') {
    return a + b;
  }
  return a + "/" + b;
}

std::string base_name(const std::string &p) {
  std::string s = strip_trailing_slashes(p);
  if (s == "/") {
    return s;
  }
  size_t pos = s.rfind('/');
  return (pos == std::string::npos) ? s : s.substr(pos + 1);
}

std::string dir_name(const std::string &p) {
  std::string s = strip_trailing_slashes(p);
  size_t pos = s.rfind('/');
  if (pos == std::string::npos) {
    return "";
  }
  if (pos == 0) {
    return "/";
  }
  return s.substr(0, pos);
}

bool mkdir_p(const std::string &path, std::string &err) {
  if (path.empty()) {
    return true;
  }
  std::string cur;
  size_t i = 0;
  if (path[0] == '/') {
    cur = "/";
    i = 1;
  }
  while (i <= path.size()) {
    size_t next = path.find('/', i);
    std::string part =
        (next == std::string::npos) ? path.substr(i) : path.substr(i, next - i);
    if (!part.empty() && part != ".") {
      cur = join_path(cur, part);
      struct stat st {};
      if (stat(cur.c_str(), &st) == 0) {
        if (!S_ISDIR(st.st_mode)) {
          err = "path exists and is not a directory: " + cur;
          return false;
        }
      } else {
        if (mkdir(cur.c_str(), 0755) != 0 && errno != EEXIST) {
          err = "mkdir(" + cur + "): " + std::strerror(errno);
          return false;
        }
        if (errno == EEXIST) {
          if (stat(cur.c_str(), &st) != 0 || !S_ISDIR(st.st_mode)) {
            err = "path exists and is not a directory: " + cur;
            return false;
          }
        }
      }
    }
    if (next == std::string::npos) {
      break;
    }
    i = next + 1;
  }
  return true;
}

bool is_all_zero(const unsigned char *buf, size_t n) {
  for (size_t i = 0; i < n; i++) {
    if (buf[i] != 0) {
      return false;
    }
  }
  return true;
}

std::string tar_field(const unsigned char *buf, size_t len) {
  size_t n = 0;
  while (n < len && buf[n] != '\0') {
    n++;
  }
  return std::string(reinterpret_cast<const char *>(buf), n);
}

bool verify_tar_checksum(const unsigned char *hdr) {
  unsigned long stored = 0;
  bool any_digit = false;
  for (size_t i = 148; i < 156; i++) {
    unsigned char c = hdr[i];
    if (c == ' ' || c == '\0') {
      if (any_digit) {
        break;
      }
      continue;
    }
    if (c < '0' || c > '7') {
      return false;
    }
    any_digit = true;
    stored = (stored << 3) | static_cast<unsigned long>(c - '0');
  }
  if (!any_digit) {
    return false;
  }
  unsigned long usum = 0;
  long ssum = 0;
  for (size_t i = 0; i < kTarBlockSize; i++) {
    unsigned char c = (i >= 148 && i < 156) ? static_cast<unsigned char>(' ') : hdr[i];
    usum += c;
    ssum += static_cast<signed char>(c);
  }
  return stored == usum || (ssum >= 0 && stored == static_cast<unsigned long>(ssum));
}

bool parse_tar_size(const unsigned char *buf, size_t len, uint64_t &out) {
  if (len == 0) {
    return false;
  }
  if (buf[0] & 0x80) {
    // GNU base-256 positive integer encoding.
    if (buf[0] & 0x40) {
      return false; // negative value unsupported
    }
    uint64_t val = static_cast<uint64_t>(buf[0] & 0x7f);
    for (size_t i = 1; i < len; i++) {
      if (val > (std::numeric_limits<uint64_t>::max() >> 8)) {
        return false;
      }
      val = (val << 8) | static_cast<uint64_t>(buf[i]);
    }
    out = val;
    return true;
  }
  uint64_t val = 0;
  bool seen_digit = false;
  for (size_t i = 0; i < len; i++) {
    unsigned char c = buf[i];
    if (c == ' ' || c == '\0') {
      if (seen_digit) {
        break;
      }
      continue;
    }
    if (c < '0' || c > '7') {
      return false;
    }
    seen_digit = true;
    if (val > (std::numeric_limits<uint64_t>::max() >> 3)) {
      return false;
    }
    val = (val << 3) | static_cast<uint64_t>(c - '0');
  }
  out = val;
  return true;
}

bool sanitize_tar_path(const std::string &raw, std::string &normalized,
                       bool &trailing_slash, std::string &err) {
  if (raw.empty()) {
    err = "empty tar entry path";
    return false;
  }
  if (raw[0] == '/') {
    err = "absolute path rejected in tar archive: " + raw;
    return false;
  }
  trailing_slash = (raw.back() == '/');
  std::vector<std::string> parts;
  size_t i = 0;
  while (i <= raw.size()) {
    size_t next = raw.find('/', i);
    std::string part =
        (next == std::string::npos) ? raw.substr(i) : raw.substr(i, next - i);
    if (part == "..") {
      err = "path traversal ('..') rejected in tar archive: " + raw;
      return false;
    }
    if (!part.empty() && part != ".") {
      parts.push_back(part);
    }
    if (next == std::string::npos) {
      break;
    }
    i = next + 1;
  }
  if (parts.empty()) {
    normalized = ".";
    return true;
  }
  normalized.clear();
  for (size_t k = 0; k < parts.size(); k++) {
    if (k > 0) {
      normalized.push_back('/');
    }
    normalized += parts[k];
  }
  return true;
}

bool parse_pax_records(const std::string &data, std::string &path_out,
                       bool &has_path, uint64_t &size_out, bool &has_size,
                       std::string &err) {
  size_t pos = 0;
  while (pos < data.size()) {
    size_t sp = data.find(' ', pos);
    if (sp == std::string::npos) {
      err = "malformed PAX record (missing length delimiter)";
      return false;
    }
    size_t rec_len = 0;
    for (size_t i = pos; i < sp; i++) {
      unsigned char c = static_cast<unsigned char>(data[i]);
      if (c < '0' || c > '9') {
        err = "malformed PAX record length";
        return false;
      }
      rec_len = rec_len * 10 + static_cast<size_t>(c - '0');
      if (rec_len > data.size()) {
        err = "PAX record length exceeds header size";
        return false;
      }
    }
    if (rec_len <= (sp - pos + 1) || pos + rec_len > data.size() ||
        data[pos + rec_len - 1] != '\n') {
      err = "malformed PAX record bounds";
      return false;
    }
    std::string kv = data.substr(sp + 1, rec_len - (sp - pos + 2));
    size_t eq = kv.find('=');
    if (eq == std::string::npos) {
      err = "malformed PAX record (missing '=')";
      return false;
    }
    std::string key = kv.substr(0, eq);
    std::string val = kv.substr(eq + 1);
    if (key == "path") {
      path_out = val;
      has_path = true;
    } else if (key == "size") {
      uint64_t v = 0;
      for (char ch : val) {
        if (ch < '0' || ch > '9') {
          err = "invalid PAX size value";
          return false;
        }
        v = v * 10 + static_cast<uint64_t>(ch - '0');
      }
      size_out = v;
      has_size = true;
    }
    pos += rec_len;
  }
  return true;
}

struct tar_reader {
  gzFile gz = nullptr;
  FILE *fp = nullptr;
  bool is_gz = false;

  bool open(const std::string &path, std::string &err) {
    FILE *probe = std::fopen(path.c_str(), "rb");
    if (!probe) {
      err = "cannot open '" + path + "': " + std::strerror(errno);
      return false;
    }
    unsigned char magic[2] = {0, 0};
    size_t n = std::fread(magic, 1, 2, probe);
    int ferr = std::ferror(probe);
    std::fclose(probe);
    if (ferr) {
      err = "failed reading header of '" + path + "'";
      return false;
    }
    if (n == 2 && magic[0] == 0x1f && magic[1] == 0x8b) {
      is_gz = true;
      gz = gzopen(path.c_str(), "rb");
      if (!gz) {
        err = "gzopen failed for '" + path + "': " + std::strerror(errno);
        return false;
      }
      return true;
    }
    fp = std::fopen(path.c_str(), "rb");
    if (!fp) {
      err = "cannot open '" + path + "': " + std::strerror(errno);
      return false;
    }
    return true;
  }

  // Returns bytes read (>= 0), or -1 on error (with err set).
  long read_some(unsigned char *buf, size_t max_bytes, std::string &err) {
    if (is_gz) {
      int n = gzread(gz, buf, static_cast<unsigned int>(max_bytes));
      if (n < 0) {
        int errnum = 0;
        const char *msg = gzerror(gz, &errnum);
        err = std::string("gzread failed: ") + (msg ? msg : "unknown error");
        return -1;
      }
      return n;
    }
    size_t n = std::fread(buf, 1, max_bytes, fp);
    if (n == 0 && std::ferror(fp)) {
      err = std::string("fread failed: ") + std::strerror(errno);
      return -1;
    }
    return static_cast<long>(n);
  }

  // Returns 1 on full read, 0 on clean EOF at offset 0, -1 on error/truncated EOF.
  int read_exact_or_eof(unsigned char *buf, size_t n, std::string &err) {
    size_t total = 0;
    while (total < n) {
      long got = read_some(buf + total, n - total, err);
      if (got < 0) {
        return -1;
      }
      if (got == 0) {
        if (total == 0) {
          return 0;
        }
        err = "unexpected EOF in tar archive";
        return -1;
      }
      total += static_cast<size_t>(got);
    }
    return 1;
  }

  bool read_exact(unsigned char *buf, size_t n, std::string &err) {
    int rc = read_exact_or_eof(buf, n, err);
    if (rc == 0) {
      err = "unexpected EOF in tar archive";
      return false;
    }
    return rc > 0;
  }

  bool close(std::string &err) {
    bool ok = true;
    if (gz) {
      int rc = gzclose(gz);
      gz = nullptr;
      if (rc != Z_OK) {
        err = "gzclose failed (zlib error " + std::to_string(rc) + ")";
        ok = false;
      }
    }
    if (fp) {
      if (std::fclose(fp) != 0) {
        err = std::string("fclose failed: ") + std::strerror(errno);
        ok = false;
      }
      fp = nullptr;
    }
    return ok;
  }

  ~tar_reader() {
    if (gz) {
      gzclose(gz);
    }
    if (fp) {
      std::fclose(fp);
    }
  }
};

octave_value_list wasi32_untar_gz(const octave_value_list &args, int) {
  if (args.length() != 2 || !args(0).is_string() || !args(1).is_string()) {
    error("__wasi32_untar_gz__: expected (archive_path, outdir) strings");
  }
  const std::string archive = args(0).string_value();
  const std::string outdir = strip_trailing_slashes(args(1).string_value());
  if (archive.empty() || outdir.empty()) {
    error("__wasi32_untar_gz__: archive_path and outdir must be non-empty");
  }

  std::string err;
  if (!mkdir_p(outdir, err)) {
    error("__wasi32_untar_gz__: %s", err.c_str());
  }

  tar_reader reader;
  if (!reader.open(archive, err)) {
    error("__wasi32_untar_gz__: %s", err.c_str());
  }

  std::vector<std::string> extracted;
  std::vector<unsigned char> iobuf(kIoBufSize);
  unsigned char hdr[kTarBlockSize];
  std::string gnu_longname;
  std::string pax_path;
  bool has_pax_path = false;
  uint64_t pax_size = 0;
  bool has_pax_size = false;

  while (true) {
    int rc = reader.read_exact_or_eof(hdr, kTarBlockSize, err);
    if (rc < 0) {
      error("__wasi32_untar_gz__: %s (%s)", err.c_str(), archive.c_str());
    }
    if (rc == 0 || is_all_zero(hdr, kTarBlockSize)) {
      break;
    }
    if (!verify_tar_checksum(hdr)) {
      error("__wasi32_untar_gz__: corrupt tar header checksum in '%s'",
            archive.c_str());
    }

    uint64_t size = 0;
    if (!parse_tar_size(hdr + 124, 12, size)) {
      error("__wasi32_untar_gz__: invalid tar entry size in '%s'",
            archive.c_str());
    }

    unsigned char typeflag = hdr[156];
    if (typeflag != 'L' && typeflag != 'x' && typeflag != 'g' && has_pax_size) {
      size = pax_size;
      has_pax_size = false;
    }
    uint64_t pad = (kTarBlockSize - (size % kTarBlockSize)) % kTarBlockSize;

    if (typeflag == 'L') {
      if (size > kMaxLongName) {
        error("__wasi32_untar_gz__: GNU longname entry too large (%llu bytes)",
              static_cast<unsigned long long>(size));
      }
      gnu_longname.resize(static_cast<size_t>(size));
      if (size > 0 &&
          !reader.read_exact(reinterpret_cast<unsigned char *>(&gnu_longname[0]),
                             static_cast<size_t>(size), err)) {
        error("__wasi32_untar_gz__: %s", err.c_str());
      }
      while (!gnu_longname.empty() && gnu_longname.back() == '\0') {
        gnu_longname.pop_back();
      }
      if (pad > 0 && !reader.read_exact(iobuf.data(), static_cast<size_t>(pad), err)) {
        error("__wasi32_untar_gz__: %s", err.c_str());
      }
      continue;
    }

    if (typeflag == 'x' || typeflag == 'g') {
      if (size > kMaxLongName) {
        error("__wasi32_untar_gz__: PAX header entry too large (%llu bytes)",
              static_cast<unsigned long long>(size));
      }
      std::string pax_data(static_cast<size_t>(size), '\0');
      if (size > 0 &&
          !reader.read_exact(reinterpret_cast<unsigned char *>(&pax_data[0]),
                             static_cast<size_t>(size), err)) {
        error("__wasi32_untar_gz__: %s", err.c_str());
      }
      if (pad > 0 && !reader.read_exact(iobuf.data(), static_cast<size_t>(pad), err)) {
        error("__wasi32_untar_gz__: %s", err.c_str());
      }
      std::string tmp_path;
      bool tmp_has_path = false;
      uint64_t tmp_size = 0;
      bool tmp_has_size = false;
      if (!parse_pax_records(pax_data, tmp_path, tmp_has_path, tmp_size,
                             tmp_has_size, err)) {
        error("__wasi32_untar_gz__: %s (%s)", err.c_str(), archive.c_str());
      }
      if (typeflag == 'x') {
        if (tmp_has_path) {
          pax_path = tmp_path;
          has_pax_path = true;
        }
        if (tmp_has_size) {
          pax_size = tmp_size;
          has_pax_size = true;
        }
      }
      continue;
    }

    std::string raw_name;
    if (has_pax_path) {
      raw_name = pax_path;
      pax_path.clear();
      has_pax_path = false;
    } else if (!gnu_longname.empty()) {
      raw_name = gnu_longname;
      gnu_longname.clear();
    } else {
      std::string name = tar_field(hdr, 100);
      if (std::memcmp(hdr + 257, "ustar", 5) == 0) {
        std::string prefix = tar_field(hdr + 345, 155);
        if (!prefix.empty()) {
          raw_name = prefix + "/" + name;
        } else {
          raw_name = name;
        }
      } else {
        raw_name = name;
      }
    }

    std::string rel;
    bool trailing_slash = false;
    if (!sanitize_tar_path(raw_name, rel, trailing_slash, err)) {
      error("__wasi32_untar_gz__: %s", err.c_str());
    }

    if (typeflag == '5' ||
        ((typeflag == '0' || typeflag == '\0') && trailing_slash)) {
      if (size != 0) {
        error("__wasi32_untar_gz__: directory entry '%s' has non-zero size",
              raw_name.c_str());
      }
      if (rel != ".") {
        std::string full_dir = join_path(outdir, rel);
        if (!mkdir_p(full_dir, err)) {
          error("__wasi32_untar_gz__: %s", err.c_str());
        }
        extracted.push_back(rel + "/");
      }
      continue;
    }

    if (typeflag == '0' || typeflag == '\0') {
      if (rel == ".") {
        error("__wasi32_untar_gz__: invalid regular file entry name '%s'",
              raw_name.c_str());
      }
      std::string full_path = join_path(outdir, rel);
      std::string parent = dir_name(full_path);
      if (!mkdir_p(parent, err)) {
        error("__wasi32_untar_gz__: %s", err.c_str());
      }
      FILE *out = std::fopen(full_path.c_str(), "wb");
      if (!out) {
        error("__wasi32_untar_gz__: cannot create '%s': %s", full_path.c_str(),
              std::strerror(errno));
      }
      uint64_t remaining = size;
      while (remaining > 0) {
        size_t chunk =
            static_cast<size_t>(std::min<uint64_t>(remaining, iobuf.size()));
        if (!reader.read_exact(iobuf.data(), chunk, err)) {
          std::fclose(out);
          error("__wasi32_untar_gz__: %s while extracting '%s'", err.c_str(),
                raw_name.c_str());
        }
        if (std::fwrite(iobuf.data(), 1, chunk, out) != chunk) {
          std::string werr = std::strerror(errno);
          std::fclose(out);
          error("__wasi32_untar_gz__: write failed for '%s': %s",
                full_path.c_str(), werr.c_str());
        }
        remaining -= chunk;
      }
      if (std::fclose(out) != 0) {
        error("__wasi32_untar_gz__: close failed for '%s': %s",
              full_path.c_str(), std::strerror(errno));
      }
      if (pad > 0 && !reader.read_exact(iobuf.data(), static_cast<size_t>(pad), err)) {
        error("__wasi32_untar_gz__: %s while skipping padding for '%s'",
              err.c_str(), raw_name.c_str());
      }
      extracted.push_back(rel);
      continue;
    }

    error("__wasi32_untar_gz__: unsupported tar entry type '%c' (0x%02x) for '%s'",
          std::isprint(typeflag) ? static_cast<char>(typeflag) : '?',
          static_cast<unsigned int>(typeflag), raw_name.c_str());
  }

  if (!reader.close(err)) {
    error("__wasi32_untar_gz__: %s (%s)", err.c_str(), archive.c_str());
  }

  Cell out(dim_vector(static_cast<octave_idx_type>(extracted.size()), 1));
  for (size_t i = 0; i < extracted.size(); i++) {
    out(static_cast<octave_idx_type>(i), 0) = extracted[i];
  }
  return octave_value(out);
}

bool copy_file_single(const std::string &src, const std::string &dst,
                      std::string &err) {
  struct stat st_src {};
  if (stat(src.c_str(), &st_src) != 0) {
    err = "stat(" + src + "): " + std::strerror(errno);
    return false;
  }
  struct stat st_dst {};
  if (stat(dst.c_str(), &st_dst) == 0) {
    if (S_ISDIR(st_dst.st_mode)) {
      err = "cannot overwrite directory '" + dst + "' with non-directory '" +
            src + "'";
      return false;
    }
    if (st_src.st_ino != 0 && st_src.st_dev == st_dst.st_dev &&
        st_src.st_ino == st_dst.st_ino) {
      err = "'" + src + "' and '" + dst + "' are the same file";
      return false;
    }
  }

  FILE *in = std::fopen(src.c_str(), "rb");
  if (!in) {
    err = "cannot open '" + src + "' for reading: " + std::strerror(errno);
    return false;
  }
  FILE *out = std::fopen(dst.c_str(), "wb");
  if (!out) {
    err = "cannot open '" + dst + "' for writing: " + std::strerror(errno);
    std::fclose(in);
    return false;
  }

  std::vector<unsigned char> buf(kIoBufSize);
  while (true) {
    size_t n = std::fread(buf.data(), 1, buf.size(), in);
    if (n > 0) {
      if (std::fwrite(buf.data(), 1, n, out) != n) {
        err = "write failed for '" + dst + "': " + std::strerror(errno);
        std::fclose(in);
        std::fclose(out);
        return false;
      }
    }
    if (n < buf.size()) {
      if (std::ferror(in)) {
        err = "read failed for '" + src + "': " + std::strerror(errno);
        std::fclose(in);
        std::fclose(out);
        return false;
      }
      break;
    }
  }

  bool ok = true;
  if (std::fclose(out) != 0) {
    err = "close failed for '" + dst + "': " + std::strerror(errno);
    ok = false;
  }
  if (std::fclose(in) != 0 && ok) {
    err = "close failed for '" + src + "': " + std::strerror(errno);
    ok = false;
  }
  return ok;
}

bool copy_recursive(const std::string &src, const std::string &dst,
                    std::string &err) {
  struct stat st_src {};
  if (lstat(src.c_str(), &st_src) != 0) {
    err = "lstat(" + src + "): " + std::strerror(errno);
    return false;
  }
  if (S_ISLNK(st_src.st_mode)) {
    err = "symlinks are not supported: " + src;
    return false;
  }
  if (!S_ISDIR(st_src.st_mode)) {
    return copy_file_single(src, dst, err);
  }

  struct stat st_dst {};
  if (stat(dst.c_str(), &st_dst) == 0) {
    if (!S_ISDIR(st_dst.st_mode)) {
      err = "cannot overwrite non-directory '" + dst + "' with directory '" +
            src + "'";
      return false;
    }
  } else {
    if (mkdir(dst.c_str(), 0755) != 0) {
      err = "mkdir(" + dst + "): " + std::strerror(errno);
      return false;
    }
  }

  DIR *dp = opendir(src.c_str());
  if (!dp) {
    err = "opendir(" + src + "): " + std::strerror(errno);
    return false;
  }
  std::vector<std::string> names;
  while (struct dirent *de = readdir(dp)) {
    std::string nm = de->d_name;
    if (nm == "." || nm == "..") {
      continue;
    }
    names.push_back(nm);
  }
  closedir(dp);

  for (const auto &nm : names) {
    if (!copy_recursive(join_path(src, nm), join_path(dst, nm), err)) {
      return false;
    }
  }
  return true;
}

bool remove_recursive(const std::string &path, std::string &err) {
  struct stat st {};
  if (lstat(path.c_str(), &st) != 0) {
    err = "lstat(" + path + "): " + std::strerror(errno);
    return false;
  }
  if (!S_ISDIR(st.st_mode)) {
    if (unlink(path.c_str()) != 0) {
      err = "unlink(" + path + "): " + std::strerror(errno);
      return false;
    }
    return true;
  }
  DIR *dp = opendir(path.c_str());
  if (!dp) {
    err = "opendir(" + path + "): " + std::strerror(errno);
    return false;
  }
  std::vector<std::string> names;
  while (struct dirent *de = readdir(dp)) {
    std::string nm = de->d_name;
    if (nm == "." || nm == "..") {
      continue;
    }
    names.push_back(nm);
  }
  closedir(dp);

  for (const auto &nm : names) {
    if (!remove_recursive(join_path(path, nm), err)) {
      return false;
    }
  }
  if (rmdir(path.c_str()) != 0) {
    err = "rmdir(" + path + "): " + std::strerror(errno);
    return false;
  }
  return true;
}

std::string resolve_target_path(const std::string &src, const std::string &dst) {
  struct stat st_dst {};
  if (stat(dst.c_str(), &st_dst) == 0 && S_ISDIR(st_dst.st_mode)) {
    return join_path(dst, base_name(src));
  }
  return dst;
}

octave_value_list wasi32_copyfile(const octave_value_list &args, int) {
  if (args.length() != 2 || !args(0).is_string() || !args(1).is_string()) {
    error("__wasi32_copyfile__: expected (src, dst) strings");
  }
  const std::string src = strip_trailing_slashes(args(0).string_value());
  const std::string dst = args(1).string_value();
  if (src.empty() || dst.empty()) {
    octave_value_list ret(2);
    ret(0) = false;
    ret(1) = "src and dst must be non-empty";
    return ret;
  }

  std::string target = resolve_target_path(src, dst);
  std::string err;
  bool ok = copy_recursive(src, target, err);
  octave_value_list ret(2);
  ret(0) = ok;
  ret(1) = ok ? std::string() : err;
  return ret;
}

octave_value_list wasi32_movefile(const octave_value_list &args, int) {
  if (args.length() != 2 || !args(0).is_string() || !args(1).is_string()) {
    error("__wasi32_movefile__: expected (src, dst) strings");
  }
  const std::string src = strip_trailing_slashes(args(0).string_value());
  const std::string dst = args(1).string_value();
  if (src.empty() || dst.empty()) {
    octave_value_list ret(2);
    ret(0) = false;
    ret(1) = "src and dst must be non-empty";
    return ret;
  }

  std::string target = resolve_target_path(src, dst);
  if (std::rename(src.c_str(), target.c_str()) == 0) {
    octave_value_list ret(2);
    ret(0) = true;
    ret(1) = std::string();
    return ret;
  }
  int ren_errno = errno;
  std::string err;
  if (ren_errno == EXDEV) {
    if (copy_recursive(src, target, err) && remove_recursive(src, err)) {
      octave_value_list ret(2);
      ret(0) = true;
      ret(1) = std::string();
      return ret;
    }
  } else {
    err = "rename('" + src + "', '" + target + "'): " + std::strerror(ren_errno);
  }
  octave_value_list ret(2);
  ret(0) = false;
  ret(1) = err;
  return ret;
}

} // namespace

void wasi32_register_static_dldfcn(octave::interpreter &interp) {
  octave::symbol_table &symtab = interp.get_symbol_table();
  octave::dynamic_library empty_shl;
  const struct {
    const char *name;
    octave_function *(*installer)(const octave::dynamic_library &, bool);
  } entries[] = {
      {"__glpk__", G__glpk__},
      {"convhulln", Gconvhulln},
      {"__delaunayn__", G__delaunayn__},
      {"__voronoi__", G__voronoi__},
      {"fftw", Gfftw},
      {"gzip", Ggzip},
      {"bzip2", Gbzip2},
  };
  for (const auto &e : entries) {
    octave_function *fcn = e.installer(empty_shl, false);
    if (fcn) {
      symtab.install_built_in_function(e.name, octave_value(fcn));
    }
  }

  symtab.install_built_in_function(
      "__wasi32_untar_gz__",
      octave_value(new octave_builtin(wasi32_untar_gz, "__wasi32_untar_gz__")));
  symtab.install_built_in_function(
      "__wasi32_copyfile__",
      octave_value(new octave_builtin(wasi32_copyfile, "__wasi32_copyfile__")));
  symtab.install_built_in_function(
      "__wasi32_movefile__",
      octave_value(new octave_builtin(wasi32_movefile, "__wasi32_movefile__")));
}
