import SwiftUI

@main
struct ChanClientApp: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
        }
    }
}

struct ContentView: View {
    private let homeURL = URL(string: "https://www.4chan.org/")!

    @State private var backgroundColor = Color(red: 1.0, green: 1.0, blue: 238.0 / 255.0)
    @State private var isDarkTheme = false

    var body: some View {
        ZStack {
            backgroundColor
                .ignoresSafeArea()

            WebView(url: homeURL) { rgbColor, isDark in
                backgroundColor = rgbColor
                isDarkTheme = isDark
            }
            .ignoresSafeArea()
        }
        .preferredColorScheme(isDarkTheme ? .dark : .light)
    }
}
