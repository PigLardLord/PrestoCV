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
        return .left
    }

    /// Closes the chat. Every answer given is kept, and the next chat goes on from there.
    public func closeCoach() {
        guard let coach else { return }
        leftCoach = coach
        self.coach = nil
    }

    /// The chat's status changed. The view forwards every change and decides nothing: a finished chat closes and hands
    /// its draft to the editor, and any other status leaves it on the screen (R5). The session stays kept until the
    /// editor stored the CV, so neither a crash nor an editor that could not be left meanwhile loses an answer.
    public func coachStatusChanged() {
        guard let coach, let draft = coach.result else { return }
        closeCoach()
        open(.draft(draft), review: nil, stored: { coach.cvStored() })
    }
}
