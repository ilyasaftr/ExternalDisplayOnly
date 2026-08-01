import AppKit
import CoreGraphics
import Foundation

private func displayReconfigurationCallback(
    _: CGDirectDisplayID,
    _: CGDisplayChangeSummaryFlags,
    userInfo: UnsafeMutableRawPointer?
) {
    guard let userInfo else { return }
    let monitor = Unmanaged<DisplayEventMonitor>.fromOpaque(userInfo).takeUnretainedValue()
    DispatchQueue.main.async {
        MainActor.assumeIsolated {
            monitor.receiveDisplayEvent()
        }
    }
}

@MainActor
final class DisplayEventMonitor {
    private var handler: (() -> Void)?

    /// Observer tokens are created and removed only on the main actor; deinit
    /// reads them to clean up without an isolated call. nonisolated(unsafe) is
    /// safe because deinit cannot race a main-actor mutation.
    nonisolated(unsafe) private var wakeObserver: NSObjectProtocol?
    nonisolated(unsafe) private var screenObserver: NSObjectProtocol?
    private var isRunning = false

    func start(handler: @escaping () -> Void) {
        guard !isRunning else { return }
        isRunning = true
        self.handler = handler

        let pointer = Unmanaged.passUnretained(self).toOpaque()
        CGDisplayRegisterReconfigurationCallback(displayReconfigurationCallback, pointer)

        wakeObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            DispatchQueue.main.async {
                MainActor.assumeIsolated { self?.handler?() }
            }
        }

        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            DispatchQueue.main.async {
                MainActor.assumeIsolated { self?.handler?() }
            }
        }
    }

    func stop() {
        guard isRunning else { return }
        CGDisplayRemoveReconfigurationCallback(
            displayReconfigurationCallback,
            Unmanaged.passUnretained(self).toOpaque()
        )
        if let wakeObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(wakeObserver)
        }
        if let screenObserver {
            NotificationCenter.default.removeObserver(screenObserver)
        }
        wakeObserver = nil
        screenObserver = nil
        handler = nil
        isRunning = false
    }

    fileprivate func receiveDisplayEvent() {
        handler?()
    }

    deinit {
        // Remove every observer, not just the CG callback, if the object is
        // deallocated without an explicit stop(). The `isRunning` guard makes
        // this safe even when stop() already ran.
        guard isRunning else { return }
        CGDisplayRemoveReconfigurationCallback(
            displayReconfigurationCallback,
            Unmanaged.passUnretained(self).toOpaque()
        )
        if let wakeObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(wakeObserver)
        }
        if let screenObserver {
            NotificationCenter.default.removeObserver(screenObserver)
        }
    }
}
