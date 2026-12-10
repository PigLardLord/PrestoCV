import Foundation
import Synchronization

/// A task executor of a test's own: the jobs of a task that prefers it run one after the other on a thread it starts for
/// each run of jobs, and which ends when no job is left; never on the threads of the pool that the other tests of the run share. A test whose verdict waits on such a job no
/// longer depends on what the other tests do with the pool: one that keeps every thread of it busy, or blocked, delays
/// nothing here (#722). Code that an actor isolates still runs on its actor.
final class OwnThreadExecutor: TaskExecutor {
    private struct State {
        var jobs: [UnownedJob] = []
        /// Whether a thread runs the jobs: from the first job enqueued until it finds none left.
        var running = false
    }

    private let state = Mutex(State())

    /// Whether it has nothing left to run: no job waits, and none runs. A job enqueued while one runs, from that job or
    /// from another thread, keeps it busy, so it is idle only once what it was given has run as far as it can go on it.
    var isIdle: Bool { state.withLock { !$0.running } }

    func enqueue(_ job: consuming ExecutorJob) {
        let job = UnownedJob(job)
        let starts = state.withLock { state in
            state.jobs.append(job)
            defer { state.running = true }
            return !state.running
        }
        if starts { Thread { self.runAll() }.start() }
    }

    private func runAll() {
        while let job = state.withLock({ state -> UnownedJob? in
            guard !state.jobs.isEmpty else {
                state.running = false
                return nil
            }
            return state.jobs.removeFirst()
        }) {
            job.runSynchronously(on: asUnownedTaskExecutor())
        }
    }
}
