import Foundation

/// A value that is computed on a thread of its own.
///
/// Parsing a document goes as deep into the stack as the document is nested.
/// The threads of Dispatch and of Swift concurrency have 512 KB of stack, too little for documents that the main thread
/// can parse with its 8 MB, so this starts a thread with a larger stack instead.
// `@unchecked`: `value` is written once, before the signal that `wait()` waits for.
package final class Background<Value>: @unchecked Sendable {
    private var value: Value?
    private let isDone = DispatchSemaphore(value: 0)

    package init(_ compute: @escaping @Sendable () -> Value) {
        let thread = Thread {
            self.value = compute()
            self.isDone.signal()
        }
        thread.stackSize = 16 << 20
        thread.start()
    }

    /// The value, once it is computed. Call this only once.
    package func wait() -> Value {
        isDone.wait()
        return value!
    }
}
