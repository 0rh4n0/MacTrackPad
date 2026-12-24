import Foundation
import TrackCore

// Layout of MultitouchSupport's per-finger record (96 bytes), reverse engineered by the community.
struct MTPoint { var x: Float; var y: Float }
struct MTVector { var pos: MTPoint; var vel: MTPoint }
struct MTTouch {
    var frame: Int32
    var timestamp: Double
    var identifier: Int32
    var state: Int32       // 4 = make touch, 5 = touching; others are hover/lift
    var fingerID: Int32
    var handID: Int32
    var normalized: MTVector
    var size: Float
    var zero1: Int32
    var angle: Float
    var majorAxis: Float
    var minorAxis: Float
    var mm: MTVector
    var zero2: (Int32, Int32)
    var unk2: Float
}

private typealias ContactCallback = @convention(c) (UnsafeMutableRawPointer?, UnsafeMutableRawPointer?, Int32, Double, Int32) -> Int32
private typealias CreateList = @convention(c) () -> Unmanaged<CFArray>?
private typealias Register = @convention(c) (UnsafeMutableRawPointer, ContactCallback) -> Void
private typealias StartStop = @convention(c) (UnsafeMutableRawPointer, Int32) -> Int32

/// Raw trackpad access via the private MultitouchSupport.framework, loaded at runtime.
enum Multitouch {
    /// Called on the main queue with (device, touching fingers, timestamp).
    static var onFrame: ((Int, [Touch], Double) -> Void)?
    private static var devices: CFArray?
    private static let lib = dlopen("/System/Library/PrivateFrameworks/MultitouchSupport.framework/MultitouchSupport", RTLD_NOW)
    private static func sym<T>(_ name: String, _: T.Type) -> T? { dlsym(lib, name).map { unsafeBitCast($0, to: T.self) } }

    private static let callback: ContactCallback = { device, data, count, timestamp, _ in
        var touches: [Touch] = []
        let fingers = data?.assumingMemoryBound(to: MTTouch.self)
        for i in 0..<Int(count) {
            guard let f = fingers?[i], f.state == 4 || f.state == 5 else { continue }
            touches.append(Touch(id: Int(f.identifier), x: Double(f.normalized.pos.x), y: Double(f.normalized.pos.y)))
        }
        let dev = Int(bitPattern: device)
        DispatchQueue.main.async { onFrame?(dev, touches, timestamp) }
        return 0
    }

    private static var deviceRefs: [UnsafeMutableRawPointer] {
        guard let devices else { return [] }
        return (0..<CFArrayGetCount(devices)).compactMap { UnsafeMutableRawPointer(mutating: CFArrayGetValueAtIndex(devices, $0)) }
    }

    @discardableResult
    static func start() -> Bool {
        precondition(MemoryLayout<MTTouch>.stride == 96, "MTTouch layout mismatch")
        stop()
        guard let create = sym("MTDeviceCreateList", CreateList.self),
              let register = sym("MTRegisterContactFrameCallback", Register.self),
              let startDevice = sym("MTDeviceStart", StartStop.self) else { return false }
        devices = create()?.takeRetainedValue()
        for d in deviceRefs { register(d, callback); _ = startDevice(d, 0) }
        return !deviceRefs.isEmpty
    }

    static func stop() {
        if let unregister = sym("MTUnregisterContactFrameCallback", Register.self),
           let stopDevice = sym("MTDeviceStop", StartStop.self) {
            for d in deviceRefs { unregister(d, callback); _ = stopDevice(d, 0) }
        }
        devices = nil
    }
}
