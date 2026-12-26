// Register statically linked dldfcn modules for single-threaded wasm32-wasip1 (zero dlopen).
#include <octave/oct.h>
#include <octave/interpreter.h>
#include <octave/oct-shlib.h>
#include <octave/symtab.h>

extern "C" {
octave_function *G__glpk__(const octave::dynamic_library &shl, bool relative);
octave_function *Gconvhulln(const octave::dynamic_library &shl, bool relative);
octave_function *G__delaunayn__(const octave::dynamic_library &shl, bool relative);
octave_function *G__voronoi__(const octave::dynamic_library &shl, bool relative);
octave_function *Gfftw(const octave::dynamic_library &shl, bool relative);
octave_function *Ggzip(const octave::dynamic_library &shl, bool relative);
octave_function *Gbzip2(const octave::dynamic_library &shl, bool relative);
}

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
}
