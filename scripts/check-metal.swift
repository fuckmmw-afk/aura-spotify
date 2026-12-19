// Compiles .metal files the way the phone does (at run time, from source), on the CI Mac.
import Foundation
import Metal

guard let device = MTLCreateSystemDefaultDevice() else {
    print("::warning::no Metal device on this runner, shaders not checked")
    exit(0)
}
var failed = false
for path in CommandLine.arguments.dropFirst() {
    let source = try! String(contentsOfFile: path, encoding: .utf8)
    do {
        _ = try device.makeLibrary(source: source, options: nil)
        print("ok \(path) on \(device.name)")
    } catch {
        print("::error::\(path): \(error)")
        failed = true
    }
}
exit(failed ? 1 : 0)
