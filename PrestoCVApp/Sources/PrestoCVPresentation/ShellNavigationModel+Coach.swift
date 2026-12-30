import PrestoCVWorkflowPorts

extension ShellNavigationModel {

    /// Shows the coach's chat over the shell (#719); what is open stays under it. An editor whose text cannot be stored
    /// as it is keeps the person in it, since the CV of the last answer could not take its place. While the chat shows,
    /// the same one stays.
    @discardableResult
    public func showCoach() -> LeaveVerdict {
        guard coach == nil else { return .left }
        if let status = blockingStatus { return .stayed(status) }
        coach = makeCoach { [weak self] in await self?.storedBeforeTheCoach() }
        reminder.chatOpened()
        return .left
    }

    /// Closes the chat. Every answer given is kept, and the next chat goes on from there: the notice of the questions
    /// left halfway shows, unless the chat finished and its CV goes to the editor.
    public func closeCoach() {
        guard let coach else { return }
        coach.closed()
        leftCoach = coach
        self.coach = nil
        guard coach.result == nil else { return reminder.clear() }
        Task { await readReminder() }
    }

    /// Looks whether the coach's questions were left halfway, for the notice, once the chat closed last has kept its
    /// answers. The view calls it when the app comes to the front, and the shell when the chat closes. While the chat
    /// shows, or the CV it made is open and not stored yet, the answers are there, and nothing is read.
    public func readReminder() async {
        await leftCoach?.settled()
        guard coach == nil, !showsTheCoachsUnstoredCV else { return }
        await reminder.read()
    }

    /// Deletes the answers left halfway, on the person's word. The chat closed last ends its writes first, so that none
    /// brings an answer back. While the chat shows it does nothing.
    public func deleteCoachAnswers() async {
        await leftCoach?.settled()
        guard coach == nil else { return }
        await reminder.delete()
    }

    /// Whether the editor holds the CV the last chat made, which the store does not have yet.
    private var showsTheCoachsUnstoredCV: Bool {
        guard case .draft(let draft)? = detail, let made = leftCoach?.result else { return false }
        return draft.cv.id == made.cv.id && editor?.storedReference == nil
    }

    /// The chat's status changed. The view forwards every change and decides nothing: a finished chat closes and hands
    /// its draft to the editor, and any other status leaves it on the screen (R5). The session stays kept until the
    /// editor stored the CV, so neither a crash nor an editor that could not be left meanwhile loses an answer.
    public func coachStatusChanged() {
        guard let coach, let draft = coach.result else { return }
        closeCoach()
        open(.draft(draft), review: nil, stored: { [weak self] in
            coach.cvStored()
            // The lines of the trade and the profile are made from what is kept beside the CV, written only now
            Task {
                await coach.settled()
                await self?.readyLines?.load()
                await self?.proposedProfile?.load()
            }
        })
    }
}
