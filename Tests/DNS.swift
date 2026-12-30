import Foundation

// Opt-in. Runs the same Blood resolver function on a background worker.
// Each duration includes the C ABI crossing and the native resolver call.
@main struct Measure {
    static func main() async {
        for host in CommandLine.arguments.dropFirst() {
            let results = await Task.detached { () -> [Double] in
                var samples:[Double] = []
                for _ in 0...10 {
                    let start = ProcessInfo.processInfo.systemUptime
                    guard DNS.resolve(host) else { return [] }
                    samples.append((ProcessInfo.processInfo.systemUptime-start)*1000)
                }
                return samples
            }.value
            if results.isEmpty { print("Unresolved",host); exit(1) }
            print(host,String(format:"first %.3f ms, repeat median %.3f ms",results[0],
                   (results.dropFirst().sorted()[4]+results.dropFirst().sorted()[5])/2))
        }
    }
}
