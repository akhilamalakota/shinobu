import SwiftUI
import CoreLocation
import BlackoutCore

/// bitchat's public rooms (spec/FORMAT.md, "bitchat rooms"), opened from the Everyone channel. Off until the person
/// has read what a room is and said yes once; not offered in high-risk mode. A room is open only while this sheet shows
/// it and the app is on screen.
struct BitchatSheet: View {
    let name: String
    @AppStorage("bitchatRooms") private var agreed = false
    @AppStorage("tor") private var torOn = true
    @ObservedObject private var risk = HighRisk.shared
    @ObservedObject private var place = LocationService.shared
    @State private var room: BitchatRoom?
    @State private var level: Bitchat.Level?
    @State private var typed = ""
    @State private var watching = false
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var phase

    var body: some View {
        NavigationStack {
            Group {
                if risk.isOn { off }
                else if !agreed { intro }
                else if let room { BitchatRoomView(room: room, level: level) }
                else { picker }
            }
            .background(Theme.bg.ignoresSafeArea())
            .navigationTitle(room.map { "#" + $0.geohash } ?? "bitchat rooms")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    if room != nil { Button("Rooms") { leave() } }
                }
                ToolbarItem(placement: .topBarTrailing) { Button("Done") { dismiss() } }
            }
        }
        .onChange(of: phase) { _, now in if now == .active { room?.start() } else { room?.stop() } } // no links while the app is off screen
        .onDisappear { leave(); if watching { place.stop(); watching = false } }
    }

    private func open(_ geohash: String, level: Bitchat.Level?, teleported: Bool) {
        let r = BitchatRoom(geohash: geohash, name: name, teleported: teleported, viaTor: torOn)
        self.level = level
        room = r
        r.start()
    }

    private func leave() { room?.stop(); room = nil }

    private var off: some View {
        EmptyState(symbol: "eye.slash", title: "Off in high-risk mode",
                   text: "bitchat rooms are public, and the area of the map is part of every message. They stay closed while high-risk mode is on.")
    }

    private var intro: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("Talk with people on bitchat").scaledFont(26, .bold).foregroundStyle(Theme.text)
                Text("bitchat is another app for when networks fail. Its rooms are areas of the map. Everyone can read and write in an area's room, with bitchat or with Shinobu.")
                    .scaledFont(16).foregroundStyle(Theme.dim).fixedSize(horizontal: false, vertical: true)
                Card {
                    point("megaphone.fill", "Public. Nothing in a room is sealed: anyone can read it.")
                    point("mappin.and.ellipse", "The area you pick is part of every message you send there.")
                    point("globe", torOn ? "It needs internet. Messages go to public relays near the area, through Tor."
                                         : "It needs internet. Messages go to public relays near the area. They see your internet address: Connect through Tor is off.")
                    point("clock", "A room shows the last hour. Nothing of it is kept on this iPhone.")
                }
                Button("Open rooms") { agreed = true }.buttonStyle(PrimaryButton())
            }
            .padding(20)
        }
    }

    private func point(_ symbol: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: symbol).scaledFont(15, .semibold).foregroundStyle(Theme.text).frame(width: 24)
            Text(text).scaledFont(15).foregroundStyle(Theme.text).fixedSize(horizontal: false, vertical: true)
        }
    }

    private var picker: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("Your area").scaledFont(18, .bold).foregroundStyle(Theme.text)
                if let here = place.location, place.allowed {
                    Card {
                        ForEach(Bitchat.Level.allCases.filter { $0 != .building }, id: \.rawValue) { l in
                            if let g = Bitchat.geohash(lat: here.coordinate.latitude, lon: here.coordinate.longitude, precision: l.rawValue) {
                                Button { open(g, level: l, teleported: false) } label: {
                                    HStack {
                                        Text(l.title).scaledFont(16, .semibold).foregroundStyle(Theme.text)
                                        Spacer()
                                        Text("#" + g).scaledFont(15).foregroundStyle(Theme.dim)
                                        Image(systemName: "chevron.right").scaledFont(13, .semibold).foregroundStyle(Theme.faint)
                                    }
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    Text("Worked out on this iPhone from your position. Only the area's code goes out, with your messages.")
                        .scaledFont(13).foregroundStyle(Theme.faint).fixedSize(horizontal: false, vertical: true)
                } else if place.denied {
                    Text("Shinobu may not use your position. Allow it in the iPhone's Settings, or type an area's code below.")
                        .scaledFont(15).foregroundStyle(Theme.dim).fixedSize(horizontal: false, vertical: true)
                } else {
                    Text(place.allowed ? "Finding your position…" : "Your position is used on this iPhone only, to work out the rooms of your area.")
                        .scaledFont(15).foregroundStyle(Theme.dim).fixedSize(horizontal: false, vertical: true)
                    if !watching { Button("Use my position") { place.watch(); watching = true }.buttonStyle(GhostButton()) }
                }

                Text("Another area").scaledFont(18, .bold).foregroundStyle(Theme.text).padding(.top, 8)
                Text("Type an area's code as bitchat shows it, for example u09tv. People there see that you are not in the area.")
                    .scaledFont(15).foregroundStyle(Theme.dim).fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 10) {
                    TextField("Area code", text: $typed)
                        .textInputAutocapitalization(.never).autocorrectionDisabled()
                        .scaledFont(16).foregroundStyle(Theme.text)
                        .padding(.horizontal, 16).frame(minHeight: 48)
                        .background(Theme.tile, in: Capsule())
                    Button("Open") { open(code, level: Bitchat.Level(rawValue: code.count), teleported: true) }
                        .buttonStyle(GhostButton()).disabled(!Bitchat.isGeohash(code) || code.count < 2 || code.count > 8)
                }
            }
            .padding(20)
        }
        .onAppear { if place.allowed && !watching { place.watch(); watching = true } }
    }

    private var code: String { typed.trimmingCharacters(in: .whitespaces).lowercased().replacingOccurrences(of: "#", with: "") }
}

/// One open room: who is linked, the last hour's messages, and the field to write.
struct BitchatRoomView: View {
    @ObservedObject var room: BitchatRoom
    let level: Bitchat.Level?
    @State private var draft = ""
    @State private var blocking: BitchatRoom.Line?

    var body: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 4) {
                Text((level.map { $0.title + " · " } ?? "") + room.status + (room.people > 0 ? " · \(room.people) here" : ""))
                    .scaledFont(14, .semibold).foregroundStyle(Theme.dim)
                Text("Public: anyone can read this room, with bitchat or Shinobu.").scaledFont(13).foregroundStyle(Theme.faint)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 20).padding(.vertical, 10)

            if room.lines.isEmpty {
                EmptyState(symbol: "bubble.left.and.bubble.right", title: "Quiet here",
                           text: "Nobody has written in this room in the last hour, or the relays haven't answered yet.")
            } else {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(spacing: 10) {
                            ForEach(room.lines) { l in
                                // Other people's words are masked like on Everyone; your own show as written.
                                Bubble(text: l.mine ? l.text : WordFilter.clean(l.text), mine: l.mine,
                                       name: l.mine ? nil : l.name + (l.teleported ? " · elsewhere" : ""),
                                       time: ChatTime.time.string(from: l.at) + (!l.mine ? "" : l.taken ? " · sent" : l.refused ? " · a relay refused it" : " · sending…"))
                                    .contextMenu {
                                        Button { Clipboard.copy(l.text) } label: { Label("Copy", systemImage: "doc.on.doc") }
                                        if !l.mine { Button(role: .destructive) { blocking = l } label: { Label("Block", systemImage: "hand.raised") } }
                                    }
                                    .id(l.id)
                            }
                        }
                        .padding(.horizontal, 16).padding(.vertical, 12)
                    }
                    .onChange(of: room.lines.last?.id) { _, last in if let last { withAnimation(.easeOut(duration: 0.2)) { proxy.scrollTo(last, anchor: .bottom) } } }
                    .onAppear { if let last = room.lines.last?.id { proxy.scrollTo(last, anchor: .bottom) } }
                }
            }
            Composer(draft: $draft, placeholder: "Message #" + room.geohash, isPublic: true) {
                if room.send(draft) { draft = "" }
            }
            .padding(.horizontal, 16).padding(.bottom, 8)
        }
        .confirmationDialog(blocking.map { "Block \($0.name)?" } ?? "", isPresented: Binding(get: { blocking != nil }, set: { if !$0 { blocking = nil } }),
                            titleVisibility: .visible, presenting: blocking) { l in
            Button("Block", role: .destructive) { room.block(l.pubkey) }
            Button("Cancel", role: .cancel) {}
        } message: { _ in
            Text("Their messages are hidden until you close this room. In a room people can come back under a new key.")
        }
    }
}
