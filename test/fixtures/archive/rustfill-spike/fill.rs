// fill spike（工单 63 / 候选②）：Rust 覆盖实现。
// no_std + panic=abort 占位 ⇒ 零运行时依赖；wasm32-unknown-emscripten 静态库。
#![no_std]
use core::panic::PanicInfo;
#[panic_handler]
fn ph(_: &PanicInfo) -> ! { loop {} }

#[no_mangle]
pub extern "C" fn octave_fill_f64(v: f64, n: i32, dest: *mut f64) {
    let s = unsafe { core::slice::from_raw_parts_mut(dest, n as usize) };
    s.fill(v);          // 候选形态：LLVM 向量化 / bulk-memory 由此产生
}
