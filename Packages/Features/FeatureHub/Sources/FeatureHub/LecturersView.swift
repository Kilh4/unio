#if canImport(UIKit)
import SwiftUI
import SFSafeSymbols
import UnioDesignSystem
import UnioDomain

/// Crowd-sourced lecturer directory: official contact, office, office hours, and anonymous ratings
/// on three points the students chose: الشرح، الدرجات، الأسلوب.
public struct LecturersView: View {
    @Bindable var model: CommunityViewModel
    @State private var editing: Lecturer?

    public init(model: CommunityViewModel) { _model = Bindable(model) }

    public var body: some View {
        List {
            if !model.missingInstructors.isEmpty {
                Section {
                    ForEach(model.missingInstructors, id: \.self) { name in
                        Button {
                            editing = Lecturer(id: "", name: name)
                        } label: {
                            Label {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(name).foregroundStyle(UnioColor.textPrimary)
                                    Text("أضف مكتبه وساعاته").font(UnioFont.caption).foregroundStyle(UnioColor.textSecondary)
                                }
                            } icon: { Image(systemName: "person.crop.circle.badge.plus").foregroundStyle(UnioColor.brand) }
                        }
                    }
                } header: { Text("دكاترتك هالترم") } footer: {
                    Text("من جدولك. ما أضافهم أحد للحين.")
                }
            }
            Section {
                if model.lecturers.isEmpty && !model.isBusy {
                    Text("ما فيه دكاترة مضافين. كن أول من يضيف.").font(UnioFont.caption).foregroundStyle(UnioColor.textSecondary)
                }
                ForEach(model.filteredLecturers) { lecturer in
                    NavigationLink {
                        LecturerDetailView(model: model, lecturer: lecturer)
                    } label: {
                        LecturerRow(lecturer: lecturer, summary: model.summaries[lecturer.id])
                    }
                }
            } header: { Text("الدليل") } footer: {
                Text("البيانات يضيفها الطلاب. أضف بس معلومات التواصل الرسمية (إيميل الكلية، مكتب، ساعات مكتبية).")
            }
        }
        .scrollContentBackground(.hidden)
        .background(UnioBackground())
        .searchable(text: $model.search, prompt: "ابحث باسم الدكتور أو القسم")
        .navigationTitle("الدكاترة")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button { editing = Lecturer(id: "", name: "") } label: { Label("أضف دكتور", systemImage: "plus") }
            }
        }
        .overlay { if model.isBusy && model.lecturers.isEmpty { SkeletonList(count: 6, rowHeight: 64).background(UnioBackground()) } }
        .overlay(alignment: .bottom) { CommunityToast(message: $model.message) }
        .refreshable { await model.loadLecturers() }
        .task { await model.loadLecturers() }
        .sheet(item: $editing) { lecturer in
            LecturerEditSheet(model: model, lecturer: lecturer)
        }
    }
}

struct LecturerRow: View {
    let lecturer: Lecturer
    let summary: LecturerSummary?

    var body: some View {
        HStack(spacing: UnioSpacing.sm) {
            Text(String(lecturer.name.split(separator: " ").last?.prefix(1) ?? "؟"))
                .font(UnioFont.headline).foregroundStyle(.white)
                .frame(width: 40, height: 40)
                .background(UnioColor.course(lecturer.name), in: Circle())
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(lecturer.name).font(UnioFont.headline).foregroundStyle(UnioColor.textPrimary)
                if !lecturer.department.isEmpty || !lecturer.office.isEmpty {
                    Text([lecturer.department, lecturer.office].filter { !$0.isEmpty }.joined(separator: " · "))
                        .font(UnioFont.caption).foregroundStyle(UnioColor.textSecondary).lineLimit(1)
                }
            }
            Spacer(minLength: 0)
            if let summary, summary.count > 0 {
                VStack(alignment: .trailing, spacing: 0) {
                    Label(String(format: "%.1f", summary.average), systemImage: "star.fill")
                        .font(UnioFont.headline.monospacedDigit()).foregroundStyle(UnioColor.accent)
                    Text("\(summary.count) تقييم").font(.caption2).foregroundStyle(UnioColor.textSecondary)
                }
                .accessibilityElement(children: .combine)
            }
        }
        .padding(.vertical, 2)
    }
}

struct LecturerDetailView: View {
    @Bindable var model: CommunityViewModel
    @State var lecturer: Lecturer
    @State private var editing = false
    @State private var rating = false

    var body: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: UnioSpacing.xs) {
                    Text(lecturer.name).font(UnioFont.title).foregroundStyle(UnioColor.textPrimary)
                    if !lecturer.department.isEmpty {
                        Text(lecturer.department).font(UnioFont.caption).foregroundStyle(UnioColor.textSecondary)
                    }
                }
                .listRowBackground(Color.clear)
            }
            Section("التواصل والمكتب") {
                if let email = lecturer.email, let url = URL(string: "mailto:\(email)") {
                    Link(destination: url) { Label(email, systemImage: "envelope.fill") }
                }
                if let phone = lecturer.phone, let url = URL(string: "tel:\(phone.filter { $0.isNumber || $0 == "+" })") {
                    Link(destination: url) { Label(phone, systemImage: "phone.fill") }
                }
                if !lecturer.office.isEmpty { Label(lecturer.office, systemImage: "door.left.hand.open") }
                if !lecturer.officeHours.isEmpty { Label(lecturer.officeHours, systemImage: "clock.fill") }
                if lecturer.email == nil && lecturer.phone == nil && lecturer.office.isEmpty && lecturer.officeHours.isEmpty {
                    Text("ما فيه معلومات للحين").foregroundStyle(UnioColor.textSecondary)
                }
                Button { editing = true } label: { Label("عدّل المعلومات", systemImage: "pencil") }
            }
            Section {
                if let summary = model.summaries[lecturer.id], summary.count > 0 {
                    ScoreBar(title: "الشرح", value: summary.explanation)
                    ScoreBar(title: "الدرجات", value: summary.grading)
                    ScoreBar(title: "الأسلوب", value: summary.manner)
                } else {
                    Text("ما فيه تقييمات للحين").foregroundStyle(UnioColor.textSecondary)
                }
                Button { rating = true } label: { Label("قيّم الدكتور", systemImage: "star.bubble.fill") }
            } header: {
                Text("التقييم")
            } footer: {
                Text("التقييم بدون اسمك. تقدر تغيّر تقييمك أي وقت، ويُحسب تقييم واحد لكل طالب.")
            }
            if !model.reviews.isEmpty {
                Section("آراء الطلاب") {
                    ForEach(model.reviews) { review in
                        VStack(alignment: .leading, spacing: 6) {
                            HStack(spacing: UnioSpacing.xs) {
                                Chip("الشرح \(review.scores.explanation)", tint: UnioColor.brand)
                                Chip("الدرجات \(review.scores.grading)", tint: UnioColor.violet)
                                Chip("الأسلوب \(review.scores.manner)", tint: UnioColor.accent)
                            }
                            if !review.comment.isEmpty { Text(review.comment).font(UnioFont.body) }
                            HStack {
                                if let code = review.courseCode { Text(code.rawValue) }
                                Text(review.createdAt.formatted(.relative(presentation: .named)))
                            }
                            .font(.caption2).foregroundStyle(UnioColor.textSecondary)
                        }
                        .padding(.vertical, 2)
                    }
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(UnioBackground())
        .navigationTitle(lecturer.name)
        .navigationBarTitleDisplayMode(.inline)
        .overlay(alignment: .bottom) { CommunityToast(message: $model.message) }
        .task { await model.loadReviews(for: lecturer) }
        .sheet(isPresented: $editing) {
            LecturerEditSheet(model: model, lecturer: lecturer) { saved in lecturer = saved }
        }
        .sheet(isPresented: $rating) {
            RateLecturerSheet(model: model, lecturer: lecturer)
        }
    }
}

/// Average score on one axis, 1–5, as a labelled bar.
struct ScoreBar: View {
    let title: String
    let value: Double

    var body: some View {
        HStack(spacing: UnioSpacing.sm) {
            Text(title).font(UnioFont.body).frame(width: 64, alignment: .leading)
            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule().fill(UnioColor.textSecondary.opacity(0.15))
                    Capsule().fill(UnioColor.brand).frame(width: proxy.size.width * max(0, min(1, value / 5)))
                }
            }
            .frame(height: 8)
            Text(String(format: "%.1f", value)).font(UnioFont.headline.monospacedDigit()).frame(width: 36, alignment: .trailing)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue(String(format: "%.1f من 5", value))
    }
}

/// Five stars, each a 44pt target; VoiceOver adjusts it like a slider.
struct StarPicker: View {
    let title: String
    let hint: String
    @Binding var value: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(UnioFont.headline)
            Text(hint).font(UnioFont.caption).foregroundStyle(UnioColor.textSecondary)
            HStack(spacing: 0) {
                ForEach(1...5, id: \.self) { star in
                    Button {
                        value = star
                    } label: {
                        Image(systemName: star <= value ? "star.fill" : "star")
                            .font(.title2)
                            .foregroundStyle(star <= value ? UnioColor.accent : UnioColor.textSecondary.opacity(0.5))
                            .frame(width: 44, height: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .sensoryFeedback(.selection, trigger: value)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(title)
            .accessibilityValue(value == 0 ? "بدون تقييم" : "\(value) من 5")
            .accessibilityAdjustableAction { direction in
                switch direction {
                case .increment: value = min(5, value + 1)
                case .decrement: value = max(1, value - 1)
                @unknown default: break
                }
            }
        }
    }
}

struct RateLecturerSheet: View {
    @Bindable var model: CommunityViewModel
    let lecturer: Lecturer
    @Environment(\.dismiss) private var dismiss
    @State private var explanation = 0
    @State private var grading = 0
    @State private var manner = 0
    @State private var course: CourseCode?
    @State private var comment = ""

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    StarPicker(title: "الشرح", hint: "وضوح الشرح وإيصال المعلومة", value: $explanation)
                    StarPicker(title: "الدرجات", hint: "عدالة التصحيح والدرجات", value: $grading)
                    StarPicker(title: "الأسلوب", hint: "التعامل مع الطلاب والاحترام", value: $manner)
                }
                Section {
                    Picker("المادة", selection: $course) {
                        Text("بدون").tag(CourseCode?.none)
                        ForEach(Array(Set(model.myCourses)).sorted(), id: \.self) { code in
                            Text(code.rawValue).tag(CourseCode?.some(code))
                        }
                    }
                    TextField("رأيك باختصار (اختياري)", text: $comment, axis: .vertical)
                        .lineLimit(3...6)
                        .onChange(of: comment) { _, new in if new.count > 500 { comment = String(new.prefix(500)) } }
                } footer: {
                    Text("لا تكتب أسماء طلاب أو كلام مسيء. التقييم يظهر بدون اسمك.")
                }
            }
            .navigationTitle("قيّم \(lecturer.name)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("إلغاء") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("أرسل التقييم") {
                        Task {
                            let scores = LecturerScores(explanation: explanation, grading: grading, manner: manner)
                            if await model.rate(lecturer, scores: scores, courseCode: course, comment: comment) { dismiss() }
                        }
                    }
                    .disabled(explanation == 0 || grading == 0 || manner == 0 || model.isBusy)
                }
            }
        }
        .presentationDetents([.large])
    }
}

struct LecturerEditSheet: View {
    @Bindable var model: CommunityViewModel
    @State var lecturer: Lecturer
    var onSaved: (Lecturer) -> Void = { _ in }
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("اسم الدكتور", text: $lecturer.name).textContentType(.name)
                    TextField("القسم", text: $lecturer.department)
                }
                Section {
                    TextField("الإيميل الرسمي", text: Binding(get: { lecturer.email ?? "" }, set: { lecturer.email = $0 }))
                        .keyboardType(.emailAddress).textContentType(.emailAddress).textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    TextField("هاتف المكتب (اختياري)", text: Binding(get: { lecturer.phone ?? "" }, set: { lecturer.phone = $0 }))
                        .keyboardType(.phonePad)
                } header: { Text("التواصل") } footer: {
                    Text("أرقام المكتب أو التحويلة الرسمية فقط. لا تضيف جوال شخصي بدون موافقة الدكتور.")
                }
                Section("المكتب") {
                    TextField("المكتب، مثال: مبنى B، غرفة 214", text: $lecturer.office)
                    TextField("الساعات المكتبية، مثال: الأحد والثلاثاء 10 إلى 12", text: $lecturer.officeHours, axis: .vertical)
                        .lineLimit(2...4)
                }
            }
            .navigationTitle(lecturer.id.isEmpty ? "أضف دكتور" : "عدّل المعلومات")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("إلغاء") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("حفظ") {
                        Task {
                            if let saved = await model.save(lecturer) {
                                onSaved(saved)
                                dismiss()
                            }
                        }
                    }
                    .disabled(lecturer.name.trimmingCharacters(in: .whitespaces).count < 3 || model.isBusy)
                }
            }
            .overlay(alignment: .bottom) { CommunityToast(message: $model.message) }
        }
    }
}

/// Small transient message at the bottom; tap to dismiss, hides after 4 seconds.
struct CommunityToast: View {
    @Binding var message: String?

    var body: some View {
        if let text = message {
            Text(text).font(UnioFont.caption).padding(UnioSpacing.sm).unioGlass(cornerRadius: UnioRadius.md)
                .padding(.bottom, UnioSpacing.lg)
                .transition(.move(edge: .bottom).combined(with: .opacity))
                .onTapGesture { message = nil }
                .task(id: text) {
                    try? await Task.sleep(for: .seconds(4))
                    if message == text { message = nil }
                }
                .accessibilityAddTraits(.isStaticText)
        }
    }
}
#endif
