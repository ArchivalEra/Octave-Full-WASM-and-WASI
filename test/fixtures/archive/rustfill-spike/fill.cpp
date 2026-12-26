// fill spike：C++ 基线（与 Octave 树同形态：无 -msimd128 的标量循环——现役编译形态）
extern "C" void octave_fill_f64(double v, int n, double *dest) {
  for (int i = 0; i < n; i++) dest[i] = v;
}
