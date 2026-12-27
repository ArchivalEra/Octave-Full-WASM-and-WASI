## 无 shell 覆写：走进程内 __web_untar__；若输入是 gzip（magic 0x1f 0x8b 或 .gz/.tgz），先用 __web_gunzip__ 解压到临时目录
function varargout = untar (tarfile, outdir)
  if (nargin < 2 || isempty (outdir))
    outdir = ".";
  endif
  is_gz = false;
  fid = fopen (tarfile, "rb");
  if (fid >= 0)
    hdr = fread (fid, 2, "uint8");
    fclose (fid);
    if (numel (hdr) == 2 && hdr(1) == 31 && hdr(2) == 139)
      is_gz = true;
    endif
  else
    error ("untar: cannot open %s", tarfile);
  endif
  tmpdir = "";
  raw_tar = tarfile;
  unwind_protect
    if (is_gz)
      tmpdir = tempname ();
      mkdir (tmpdir);
      extracted = __web_gunzip__ (tarfile, tmpdir);
      if (iscell (extracted))
        raw_tar = extracted{1};
      else
        raw_tar = extracted;
      endif
    endif
    files = __web_untar__ (raw_tar, outdir);
  unwind_protect_cleanup
    if (! isempty (tmpdir))
      if (! strcmp (raw_tar, tarfile) && exist (raw_tar, "file"))
        unlink (raw_tar);
      endif
      if (isfolder (tmpdir))
        rmdir (tmpdir, "s");
      endif
    endif
  end_unwind_protect
  if (nargout > 0)
    varargout{1} = files;
  endif
endfunction
