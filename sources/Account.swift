import SwiftUI
import SceneKit

struct AuthView: View {
    @EnvironmentObject var session: Session
    @State private var creating = true
    @State private var name = ""
    @State private var pass = ""
    @State private var error = ""

    var body: some View {
        ZStack {
            LinearGradient(colors: [.indigo, .blue, .cyan], startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()
            GeometryReader { geo in
                ForEach(0..<14, id: \.self) { i in
                    RoundedRectangle(cornerRadius: 8)
                        .fill(Color.white.opacity(0.14))
                        .frame(width: CGFloat(40 + i * 17 % 70), height: CGFloat(40 + i * 17 % 70))
                        .rotationEffect(.degrees(Double(i * 29)))
                        .position(x: geo.size.width * CGFloat(i * 37 % 100) / 100,
                                  y: geo.size.height * CGFloat(i * 53 % 100) / 100)
                }
            }
            .ignoresSafeArea()
            VStack(spacing: 14) {
                Text("▣ BlockVerse").font(.largeTitle.bold())
                Picker("", selection: $creating) {
                    Text("هەژماری نوێ").tag(true)
                    Text("چوونەژوورەوە").tag(false)
                }
                .pickerStyle(.segmented)
                TextField("ناوی بەکارهێنەر", text: $name)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                SecureField("وشەی نهێنی", text: $pass)
                if !error.isEmpty { Text(error).foregroundStyle(.red).font(.footnote) }
                Button(creating ? "دروستکردن" : "بچۆ ژوورەوە") {
                    let n = name.trimmingCharacters(in: .whitespaces)
                    Task { error = await session.enter(n, pass, creating: creating) ?? "" }
                }
                .buttonStyle(.borderedProminent)
                .tint(.green)
            }
            .textFieldStyle(.roundedBorder)
            .padding(24)
            .frame(maxWidth: 420)
            .background(Color(.systemBackground), in: RoundedRectangle(cornerRadius: 20))
            .shadow(radius: 20)
            .padding()
        }
    }
}

struct SettingsView: View {
    @EnvironmentObject var session: Session
    @AppStorage("dark") private var dark = false
    @AppStorage("showChat") private var showChat = true
    @State private var confirm = false

    var body: some View {
        NavigationStack {
            Form {
                LabeledContent("هەژمار", value: session.user ?? "")
                Toggle("ڕووکاری تاریک", isOn: $dark)
                Toggle("چات لە ناو یاری", isOn: $showChat)
                NavigationLink("گۆڕینی وشەی نهێنی") { PasswordView() }
                Button("چوونەدەرەوە") { session.user = nil }
                Button("سڕینەوەی هەژمار", role: .destructive) { confirm = true }
            }
            .navigationTitle("Settings")
            .confirmationDialog("دڵنیایت؟", isPresented: $confirm) {
                Button("سڕینەوە", role: .destructive) { session.deleteAccount() }
            }
        }
    }
}

struct HomeView: View {
    @EnvironmentObject var session: Session
    @EnvironmentObject var store: GameStore
    @State private var playing: GameInfo?
    @AppStorage("look") private var lookData = Data()

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    HStack {
                        CharacterPreview(look: Look.load(lookData))
                            .frame(width: 110, height: 130)
                        Text("سڵاو، \(session.user ?? "")!").font(.title2.bold())
                    }
                    Text("یارییەکان").font(.headline)
                    ScrollView(.horizontal) {
                        HStack(spacing: 12) {
                            ForEach(store.games) { g in
                                Button { playing = g } label: {
                                    VStack(alignment: .leading) {
                                        RoundedRectangle(cornerRadius: 14).fill(g.color.gradient)
                                            .frame(width: 140, height: 140)
                                            .overlay(Image(systemName: "cube.fill").font(.largeTitle).foregroundStyle(.white))
                                        Text(g.name).font(.subheadline)
                                    }
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
                .padding()
            }
            .navigationTitle("Home")
        }
        .fullScreenCover(item: $playing) { g in
            PlayView(game: g).environmentObject(store)
        }
    }
}
