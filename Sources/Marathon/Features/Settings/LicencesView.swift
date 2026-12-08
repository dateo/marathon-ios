import SwiftUI

/// The app's licence and the third-party notices (IBM Plex, Lucide, SwiftTerm),
/// shown from copies of LICENSE, NOTICE and THIRD-PARTY-NOTICES.md bundled in
/// Resources/Licences (`make licences` refreshes them; CI checks they match).
struct LicencesView: View {
    var body: some View {
        List {
            Section {
                NavigationLink { LicenceText(title: "marathon for iOS", file: "LICENSE", ext: "txt") } label: {
                    Text("marathon for iOS").dateoText(.body)
                }
                NavigationLink { LicenceText(title: "Notice", file: "NOTICE", ext: "txt") } label: {
                    Text("Notice").dateoText(.body)
                }
                NavigationLink { LicenceText(title: "Third-party notices", file: "THIRD-PARTY-NOTICES", ext: "md") } label: {
                    Text("Third-party notices").dateoText(.body)
                }
            } footer: {
                Text("The app's licence (Apache-2.0) and notice, and the licences of the fonts, icons and terminal it includes. The source code is at github.com/dateo/marathon-ios.")
                    .dateoText(.caption).foregroundStyle(Theme.fgSubtle)
            }
            .dateoRow()
        }
        .dateoList()
        .navigationTitle("Licences")
        .dateoScreen()
    }
}

/// One bundled licence file as plain, selectable text.
private struct LicenceText: View {
    let title: String
    let file: String
    let ext: String

    var body: some View {
        ScrollView {
            Text(Self.load(file, ext))
                .dateoText(.data)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(Dateo.space4)
        }
        .background(Theme.bgPage)
        .navigationTitle(title)
        .dateoScreen()
    }

    private static func load(_ file: String, _ ext: String) -> String {
        guard let url = Bundle.module.url(forResource: file, withExtension: ext, subdirectory: "Licences")
                ?? Bundle.module.url(forResource: file, withExtension: ext),
              let text = try? String(contentsOf: url, encoding: .utf8) else {
            return "This build does not include \(file).\(ext). It is at https://github.com/dateo/marathon-ios."
        }
        return text
    }
}
