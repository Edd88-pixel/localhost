import SwiftUI

struct ProjectJournal: View {
  let session: Session
  @State private var filter = ""
  @State private var searching = false
  @State private var following = true
  @FocusState private var focused: Bool
  @Environment(\.accessibilityReduceMotion) private var reduced

  static func output(_ log: String, filter: String) -> String {
    if log.isEmpty { return "Aucune sortie" }
    if filter.isEmpty { return log }
    let matches = log.components(separatedBy: "\n").filter {
      $0.localizedCaseInsensitiveContains(filter)
    }
    return matches.isEmpty ? "Aucun résultat" : matches.joined(separator: "\n")
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 10) {
      HStack {
        Text("Journal").font(.headline)
        Spacer()
        if !following {
          Button("Dernières lignes", systemImage: "arrow.down") { following = true }
        }
        if searching {
          TextField("Filtrer le journal", text: $filter).frame(width: 156).focused($focused)
            .onAppear { focused = true }
            .onExitCommand {
              searching = false
              filter = ""
            }
        }
        Button {
          searching.toggle()
          filter = ""
        } label: {
          Image(systemName: searching ? "xmark" : "magnifyingglass").frame(width: 26, height: 26)
        }.help(searching ? "Fermer le filtre" : "Filtrer le journal")
          .accessibilityLabel(searching ? "Fermer le filtre" : "Filtrer le journal")
      }.buttonStyle(.plain).foregroundStyle(Ink.muted)
        .animation(reduced ? nil : .easeOut(duration: 0.15), value: searching)
      Text("$ " + (session.task.arguments ?? []).joined(separator: " "))
        .font(.system(size: 13, design: .monospaced)).lineLimit(1).textSelection(.enabled)
      ScrollViewReader { proxy in
        ScrollView {
          VStack(spacing: 0) {
            Text(Self.output(session.log, filter: filter))
              .font(.system(size: 12, design: .monospaced)).lineSpacing(5)
              .foregroundStyle(Ink.muted).textSelection(.enabled)
              .frame(maxWidth: .infinity, alignment: .topLeading).fixedSize(
                horizontal: false, vertical: true)
            Color.clear.frame(height: 1).id("tail")
          }
        }.frame(height: 210)
          .defaultScrollAnchor(.bottom, for: .initialOffset)
          .onScrollGeometryChange(for: JournalViewport.self) { geometry in
            JournalViewport(bottom: geometry.visibleRect.maxY, height: geometry.contentSize.height)
          } action: { old, new in
            if new.bottom >= new.height - 4 {
              following = true
            } else if new.height == old.height && new.bottom < old.bottom {
              following = false
            }
          }
          .onChange(of: session.log) { if following { proxy.scrollTo("tail", anchor: .bottom) } }
          .onChange(of: following) { if following { proxy.scrollTo("tail", anchor: .bottom) } }
          .onChange(of: filter) {
            following = true
            proxy.scrollTo("tail", anchor: .bottom)
          }
      }
    }
  }
}

private struct JournalViewport: Equatable {
  let bottom: CGFloat
  let height: CGFloat
}
