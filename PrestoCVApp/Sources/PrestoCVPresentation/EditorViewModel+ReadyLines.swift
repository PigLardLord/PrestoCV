internal import PrestoCVDomain

extension EditorViewModel {

    /// The CV as the form shows it now, with what the person did in the ready lines; nil until it is open.
    var shownCV: CV? { base.map(formShown) }

    /// Whether the store holds the CV with everything the form can store of what it shows.
    var storeHoldsWhatItShows: Bool { autosave?.isStored == true && autosave?.storeHoldsTheContent == true }

    /// Changes the ready lines of the open CV, or the person's texts, by a rule of the domain, on the text the form
    /// shows now, after any replacement that runs. The form shows the change at once, a field being typed keeps its
    /// text, and the autosave stores the text and the lines together. A change the domain refuses leaves the form as it
    /// is.
    /// - Returns: What `change` gave or why it was refused; nil when no CV is open.
    func changeLines<Value, Refusal: Error>(
        _ change: (inout CV) throws(Refusal) -> Value
    ) async -> Result<Value, Refusal>? {
        while let replacing { await replacing.value }
        guard let before = shownCV else { return nil }
        var after = before
        let value: Value
        do throws(Refusal) { value = try change(&after) } catch { return .failure(error) }
        guard after != before else { return .success(value) }
        base = after
        edit(form.showing(after, changedFrom: before, ids: &rowIDs))
        return .success(value)
    }

    /// The job the duties go in: the one of `row` while the form has it, else the latest (`CVSections.latestJob`).
    func job(of row: RowID?) -> EntryID? {
        form.experiences.first { $0.id == row }?.entryID ?? shownCV?.sections.latestJob
    }

    /// The row of the job with `id`.
    func row(ofJob id: EntryID) -> RowID? { form.experiences.first { $0.entryID == id }?.id }
}

private extension EditorContent {
    /// The form with what a change of the ready lines or of the person's texts did, from `before` to `after`: the
    /// summary, the descriptions and the skills. Every other field, and every row that stays, is as typed.
    func showing(_ after: CV, changedFrom before: CV, ids: inout RowIDs) -> EditorContent {
        var form = self
        if after.personal.summary != before.personal.summary { form.summary = after.personal.summary }
        for index in form.experiences.indices {
            let id = form.experiences[index].entryID
            guard let job = after.sections.experiences.first(where: { $0.id == id }),
                  job.description != before.sections.experiences.first(where: { $0.id == id })?.description
            else { continue }
            form.experiences[index].description = job.description
        }
        for index in form.education.indices {
            let id = form.education[index].entryID
            guard let study = after.sections.education.first(where: { $0.id == id }),
                  study.description != before.sections.education.first(where: { $0.id == id })?.description
            else { continue }
            form.education[index].description = study.description
        }
        for index in form.certifications.indices {
            let id = form.certifications[index].entryID
            guard let certification = after.sections.certifications.first(where: { $0.id == id }),
                  certification.description
                    != before.sections.certifications.first(where: { $0.id == id })?.description
            else { continue }
            form.certifications[index].description = certification.description
        }
        guard after.sections.skills != before.sections.skills else { return form }
        form.skills = after.sections.skills.map { skill in
            guard var row = skills.first(where: { $0.entryID == skill.id }) else {
                return SkillRow(skill, id: ids.make())
            }
            if skill != before.sections.skills.first(where: { $0.id == skill.id }) { row.name = skill.name }
            return row
        }
        return form
    }
}
