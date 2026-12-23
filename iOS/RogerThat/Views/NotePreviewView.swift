import SwiftUI

/// A note in a sheet: its words, tags and what you can do with it. Edit, or tapping the words or the space below them,
/// turns them into a text editor, so a quick fix takes two taps. A note with recordings plays them back, lighting each
/// word as it is said.
struct NotePreviewView: View {
    let noteID: UUID
    let onAddMore: () -> Void
    let onDelete: (Note) -> Void
    @Environment(NoteStore.self) private var notes
    @Environment(DictationEngine.self) private var engine
    @State private var detent: PresentationDetent = .medium
    @State private var isEditing = false
    @State private var addsTag = false
    @State private var newTag = ""
    @State private var copies = 0
    @State private var addMoreTaps = 0
    /// The height of the space for the words, so tapping anywhere in it starts editing.
    @State private var visibleHeight: CGFloat = 0
    @State private var showsCopied = false
    @State private var player = NotePlayer()
    @State private var alignment = Alignment()
    @FocusState private var editorFocused: Bool
    @FocusState private var tagFieldFocused: Bool

    /// The content size of the bottom buttons, inside the glass. The same height for all keeps the bar even.
    private static let buttonSize: CGFloat = 34
    /// The height of the "Add tag" capsule, as a `TagChip`'s.
    @ScaledMetric(relativeTo: .subheadline) private var chipHeight: CGFloat = 32

    init(noteID: UUID, onAddMore: @escaping () -> Void, onDelete: @escaping (Note) -> Void) {
        self.noteID = noteID
        self.onAddMore = onAddMore
        self.onDelete = onDelete
    }

    var body: some View {
        Group {
            if let note = self.notes.note(id: self.noteID) {
                VStack(spacing: 0) {
                    self.header(note)
                    if !self.isEditing, !note.recordings.isEmpty {
                        PlaybackBar(player: self.player, isDisabled: self.engine.phase != .idle)
                    }
                    if self.isEditing {
                        self.editor
                    } else {
                        self.preview(note)
                    }
                }
                .safeAreaInset(edge: .bottom) {
                    // Not while typing: it would sit on top of the keyboard.
                    if !self.isEditing, !self.addsTag {
                        self.actions(note)
                    }
                }
                .animation(.snappy(duration: 0.25), value: self.isEditing)
                // Not while typing: the words are matched again when you finish.
                .onChange(of: AlignmentInput(note: note, isEditing: self.isEditing), initial: true) {
                    guard !self.isEditing else { return }
                    self.align(note)
                }
            } else {
                ContentUnavailableView("This note was deleted", systemImage: "trash")
            }
        }
        .onDisappear { self.player.stop() }
        .presentationDetents([.medium, .large], selection: self.$detent)
        .presentationDragIndicator(.visible)
        // Dragging the sheet down while editing closes the keyboard; it ends editing too, so the tags and the buttons
        // come back instead of a Done with nothing to finish.
        .onChange(of: self.detent) { _, detent in
            if detent != .large, self.isEditing { self.stopEditing() }
        }
    }

    // MARK: - Parts

    private func header(_ note: Note) -> some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(Self.friendlyDate(note.createdAt))
                    .font(.headline)
                if note.duration > 0 {
                    Label {
                        Text(Duration.seconds(note.duration), format: .time(pattern: .minuteSecond))
                            .monospacedDigit()
                    } icon: {
                        Image(systemName: "waveform")
                    }
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .accessibilityLabel("Recorded for \(Self.spokenDuration(note.duration))")
                }
            }
            .accessibilityElement(children: .combine)
            Spacer(minLength: 0)
            if self.isEditing {
                Button("Done", action: self.stopEditing)
                    .buttonStyle(.glassProminent)
                    .tint(Brand.accent)
                    .fontWeight(.semibold)
            } else {
                Button("Edit", action: self.startEditing)
                    .buttonStyle(.glass)
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 24)
        .padding(.bottom, 8)
    }

    private func preview(_ note: Note) -> some View {
        ScrollView {
            // The tag chips take taps 6 points above and below what you see, so the gaps here look 6 points wider.
            VStack(alignment: .leading, spacing: 12) {
                self.tags(note)
                Group {
                    if note.text.isEmpty {
                        Text("No words yet. Tap to write some.")
                            .foregroundStyle(.secondary)
                    } else {
                        TranscriptText(text: note.text, alignment: self.alignment, player: self.player)
                            .textSelection(.enabled)
                    }
                }
                .font(.body)
                .lineSpacing(3)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(.rect)
                .onTapGesture(perform: self.startEditing)
                .accessibilityAction(named: "Edit", self.startEditing)
            }
            .padding(.horizontal, 20)
            .padding(.top, 2)
            .padding(.bottom, 20)
            // Down to the bottom of the sheet: tapping below a short note edits it too. Behind the tags, so they
            // keep their own taps.
            .frame(minHeight: self.visibleHeight, alignment: .top)
            .background {
                Color.clear
                    .contentShape(.rect)
                    .onTapGesture(perform: self.startEditing)
                    .accessibilityHidden(true)
            }
        }
        .scrollBounceBehavior(.basedOnSize)
        .scrollDismissesKeyboard(.interactively)
        .onGeometryChange(for: CGFloat.self) { proxy in
            proxy.size.height
        } action: { height in
            self.visibleHeight = height
        }
    }

    private var editor: some View {
        TextEditor(text: Binding(
            get: { self.notes.note(id: self.noteID)?.text ?? "" },
            set: { self.notes.setText($0, for: self.noteID) }
        ))
        .font(.body)
        .focused(self.$editorFocused)
        .scrollContentBackground(.hidden)
        .scrollDismissesKeyboard(.interactively)
        // The editor insets its text by 5 points; this lines it up with the header.
        .padding(.horizontal, 15)
        .onAppear { self.editorFocused = true }
    }

    // MARK: - Tags

    private func tags(_ note: Note) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            // Chips take taps a little above and below their capsules, so rows need no gap of their own.
            FlowLayout(spacing: 8, lineSpacing: 0) {
                ForEach(note.tags, id: \.self) { tag in
                    TagChip(tag, onRemove: {
                        withAnimation(.snappy) { self.notes.removeTag(tag, from: self.noteID) }
                    })
                }
                if !self.addsTag {
                    Button(action: self.startAddingTag) {
                        Label("Add tag", systemImage: "plus")
                            .font(.subheadline.weight(.medium))
                            .padding(.horizontal, 12)
                            .frame(minHeight: max(44, self.chipHeight))
                            .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(.secondary)
                    .overlay {
                        Capsule()
                            .strokeBorder(Color.secondary.opacity(0.5), style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
                            .frame(height: self.chipHeight)
                    }
                }
            }
            if self.addsTag {
                self.tagField
                let suggestions = self.suggestions(for: note)
                if !suggestions.isEmpty {
                    ScrollView(.horizontal) {
                        HStack(spacing: 8) {
                            ForEach(suggestions, id: \.self) { tag in
                                TagChip(tag, action: {
                                    withAnimation(.snappy) { self.notes.addTag(tag, to: self.noteID) }
                                    self.newTag = ""
                                })
                            }
                        }
                    }
                    .scrollIndicators(.hidden)
                    .scrollClipDisabled()
                }
            }
        }
    }

    private var tagField: some View {
        HStack(spacing: 6) {
            Text("#")
                .font(.body.weight(.semibold))
                .foregroundStyle(Brand.accent)
            TextField("New tag", text: self.$newTag)
                .focused(self.$tagFieldFocused)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.done)
                .onSubmit(self.finishAddingTag)
            Button {
                self.newTag = ""
                self.addsTag = false
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Cancel adding a tag")
        }
        .padding(.horizontal, 14)
        .frame(minHeight: 44)
        .glassEffect(.regular.interactive(), in: .capsule)
        .onAppear { self.tagFieldFocused = true }
        .onChange(of: self.tagFieldFocused) { _, focused in
            // Leaving the field keeps what you typed, as when you press Done.
            if !focused, self.addsTag { self.finishAddingTag() }
        }
    }

    /// Tags on other notes that this one does not have, the ones starting with what you typed first.
    private func suggestions(for note: Note) -> [String] {
        let unused = self.notes.allTags.filter { !note.tags.contains($0) }
        guard let typed = TagParser.normalize(self.newTag) else { return unused }
        let starting = unused.filter { $0.hasPrefix(typed) }
        let containing = unused.filter { !$0.hasPrefix(typed) && $0.contains(typed) }
        return starting + containing
    }

    // MARK: - Actions

    private func actions(_ note: Note) -> some View {
        GlassEffectContainer(spacing: 12) {
            HStack(spacing: 10) {
                // At once, as a swipe deletes: the notes screen offers Undo.
                Button(role: .destructive) {
                    self.onDelete(note)
                } label: {
                    Image(systemName: "trash")
                        .foregroundStyle(.red)
                        .frame(width: Self.buttonSize, height: Self.buttonSize)
                }
                .accessibilityLabel("Delete note")
                Button {
                    self.copy(note)
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: self.showsCopied ? "checkmark" : "doc.on.doc")
                            .contentTransition(.symbolEffect(.replace))
                        if self.showsCopied {
                            Text("Copied")
                                .font(.subheadline.weight(.semibold))
                                .fixedSize()
                        }
                    }
                    .frame(minWidth: Self.buttonSize, minHeight: Self.buttonSize)
                    .padding(.horizontal, self.showsCopied ? 4 : 0)
                }
                .buttonBorderShape(self.showsCopied ? .capsule : .circle)
                .accessibilityLabel(self.showsCopied ? "Copied" : "Copy text")
                .sensoryFeedback(.success, trigger: self.copies)
                .task(id: self.copies) {
                    guard self.copies > 0 else { return }
                    try? await Task.sleep(for: .seconds(1.6))
                    guard !Task.isCancelled else { return }
                    withAnimation(.snappy) { self.showsCopied = false }
                }
                ShareLink(item: note.text) {
                    Image(systemName: "square.and.arrow.up")
                        .frame(width: Self.buttonSize, height: Self.buttonSize)
                }
                .accessibilityLabel("Share")
                Spacer(minLength: 0)
                Button {
                    self.addMoreTaps += 1
                    // The microphone takes over the audio.
                    self.player.stop()
                    self.onAddMore()
                } label: {
                    Label("Add more", systemImage: "mic.fill")
                        .font(.headline)
                        .frame(height: Self.buttonSize)
                        .padding(.horizontal, 6)
                }
                .buttonStyle(.glassProminent)
                .buttonBorderShape(.capsule)
                .tint(Brand.accent)
                .disabled(self.engine.phase != .idle)
                .sensoryFeedback(.impact(weight: .medium), trigger: self.addMoreTaps)
            }
            .buttonStyle(.glass)
            .buttonBorderShape(.circle)
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 8)
    }

    private func copy(_ note: Note) {
        UIPasteboard.general.string = note.text
        withAnimation(.snappy) { self.showsCopied = true }
        self.copies += 1
        UIAccessibility.post(notification: .announcement, argument: "Copied")
    }

    private func startEditing() {
        if self.addsTag { self.finishAddingTag() }
        self.player.pause()
        self.isEditing = true
        self.detent = .large
        self.editorFocused = true
    }

    private func stopEditing() {
        self.editorFocused = false
        self.isEditing = false
    }

    private func startAddingTag() {
        self.newTag = ""
        withAnimation(.snappy) { self.addsTag = true }
    }

    /// Adds what was typed, if it makes a tag, and closes the field.
    private func finishAddingTag() {
        let typed = self.newTag
        self.newTag = ""
        self.addsTag = false
        guard TagParser.normalize(typed) != nil else { return }
        withAnimation(.snappy) { self.notes.addTag(typed, to: self.noteID) }
    }

    /// Matches the text to the recordings' words, for the player to light them.
    private func align(_ note: Note) {
        let spans = TranscriptAlignment.spans(in: note.text, recordings: note.recordings)
        self.alignment = Alignment(text: note.text, spans: spans)
        self.player.load(note.recordings)
        self.player.wordTimes = spans.map { ($0.start, $0.end) }
    }

    /// "1 minute, 12 seconds", for VoiceOver.
    static func spokenDuration(_ seconds: TimeInterval) -> String {
        Duration.seconds(seconds).formatted(.units(allowed: [.minutes, .seconds], width: .wide))
    }

    /// "Today, 14:32", "Yesterday, 09:05", "Monday, 18:40", then "3 Dec, 18:40" and "3 Dec 2025, 18:40".
    private static func friendlyDate(_ date: Date) -> String {
        let calendar = Calendar.current
        let time = date.formatted(date: .omitted, time: .shortened)
        let day: String
        if calendar.isDateInToday(date) {
            day = String(localized: "Today")
        } else if calendar.isDateInYesterday(date) {
            day = String(localized: "Yesterday")
        } else if let days = calendar.dateComponents(
            [.day], from: calendar.startOfDay(for: date), to: calendar.startOfDay(for: .now)
        ).day, (2..<7).contains(days) {
            day = date.formatted(.dateTime.weekday(.wide))
        } else if calendar.isDate(date, equalTo: .now, toGranularity: .year) {
            day = date.formatted(.dateTime.day().month(.abbreviated))
        } else {
            day = date.formatted(.dateTime.day().month(.abbreviated).year())
        }
        return "\(day), \(time)"
    }
}

// MARK: - Playback

/// The words matched to the recordings, and the text they were matched in: the ranges point into that text only.
private struct Alignment: Equatable {
    var text = ""
    var spans: [TranscriptAlignment.Span] = []
}

/// What the words are matched again for.
private struct AlignmentInput: Equatable {
    var text: String
    var recordings: [UUID]
    var isEditing: Bool

    init(note: Note, isEditing: Bool) {
        self.text = note.text
        self.recordings = note.recordings.map(\.id)
        self.isEditing = isEditing
    }
}

/// Play or pause the note's recordings, and where you are in them.
private struct PlaybackBar: View {
    let player: NotePlayer
    let isDisabled: Bool
    /// Where you are dragging to, until you let go.
    @State private var scrubbedTo: TimeInterval?

    var body: some View {
        let time = self.scrubbedTo ?? self.player.currentTime
        let isAtStart = !self.player.isPlaying && self.scrubbedTo == nil && time == 0
        HStack(spacing: 12) {
            Button(action: self.player.toggle) {
                Image(systemName: self.player.isPlaying ? "pause.fill" : "play.fill")
                    .font(.system(size: 15, weight: .semibold))
                    .contentTransition(.symbolEffect(.replace))
                    .frame(width: 30, height: 30)
            }
            .buttonStyle(.glassProminent)
            .buttonBorderShape(.circle)
            .tint(Brand.accent)
            .accessibilityLabel(self.player.isPlaying ? "Pause" : "Play recording")
            Slider(
                value: Binding(get: { time }, set: { self.scrubbedTo = $0 }),
                in: 0...max(self.player.duration, 0.1)
            ) { editing in
                guard !editing, let target = self.scrubbedTo else { return }
                self.player.seek(to: target)
                self.scrubbedTo = nil
            }
            .accessibilityLabel("Playback position")
            .accessibilityValue(
                "\(NotePreviewView.spokenDuration(time)) of \(NotePreviewView.spokenDuration(self.player.duration))")
            // The length before you play, then where you are.
            Text(Duration.seconds(isAtStart ? self.player.duration : time), format: .time(pattern: .minuteSecond))
                .font(.subheadline)
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
        }
        .disabled(self.isDisabled)
        .padding(.horizontal, 20)
        .padding(.bottom, 8)
    }
}

/// The note's words, with the one being said lit while it plays.
private struct TranscriptText: View {
    let text: String
    let alignment: Alignment
    let player: NotePlayer

    var body: some View {
        self.content.textRenderer(SpokenWordRenderer())
    }

    private var content: Text {
        guard let active = self.player.activeWord, self.alignment.text == self.text,
              self.alignment.spans.indices.contains(active) else { return Text(self.text) }
        let range = self.alignment.spans[active].range
        let before = Text(self.text[..<range.lowerBound])
        let word = Text(self.text[range]).foregroundStyle(Brand.accent).customAttribute(SpokenWord())
        let after = Text(self.text[range.upperBound...])
        return Text("\(before)\(word)\(after)")
    }
}

/// Marks the word being said, for `SpokenWordRenderer`.
private struct SpokenWord: TextAttribute {}

/// Draws a soft highlight behind the word being said.
private struct SpokenWordRenderer: TextRenderer {
    func draw(layout: Text.Layout, in context: inout GraphicsContext) {
        // Highlights first, so no line's letters end up under the next line's highlight.
        for line in layout {
            for run in line where run[SpokenWord.self] != nil {
                let bounds = run.typographicBounds.rect.insetBy(dx: -3, dy: -1)
                context.fill(Path(roundedRect: bounds, cornerRadius: 5), with: .color(Brand.accent.opacity(0.16)))
            }
        }
        for line in layout {
            context.draw(line)
        }
    }
}

/// Places its views in rows, starting a new row when the next one does not fit.
private struct FlowLayout: Layout {
    var spacing: CGFloat = 8
    /// Between rows.
    var lineSpacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        self.arrange(subviews, width: proposal.width ?? .infinity).size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let frames = self.arrange(subviews, width: bounds.width).frames
        for (subview, frame) in zip(subviews, frames) {
            subview.place(
                at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY),
                proposal: ProposedViewSize(frame.size)
            )
        }
    }

    private func arrange(_ subviews: Subviews, width: CGFloat) -> (size: CGSize, frames: [CGRect]) {
        var frames: [CGRect] = []
        var x: CGFloat = 0
        var y: CGFloat = 0
        var rowHeight: CGFloat = 0
        var widest: CGFloat = 0
        for subview in subviews {
            var size = subview.sizeThatFits(.unspecified)
            size.width = min(size.width, width)
            if x > 0, x + size.width > width {
                x = 0
                y += rowHeight + self.lineSpacing
                rowHeight = 0
            }
            frames.append(CGRect(origin: CGPoint(x: x, y: y), size: size))
            widest = max(widest, x + size.width)
            x += size.width + self.spacing
            rowHeight = max(rowHeight, size.height)
        }
        return (CGSize(width: widest, height: y + rowHeight), frames)
    }
}
