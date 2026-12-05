import SwiftUI

/// Plain-language steps for turning on Developer Mode, for someone who has
/// never done anything technical with their iPhone.
struct DeveloperModeGuide: View {
    static let windowID = "developer-mode"

    private struct Step: Identifiable {
        let id: Int
        let symbol: String
        let title: String
        let detail: String
    }

    private let steps: [Step] = [
        Step(id: 1, symbol: "cable.connector",
             title: "Plug your iPhone into this Mac",
             detail: "Use your charging cable. Unlock your iPhone (Face ID or your passcode)."),
        Step(id: 2, symbol: "hand.tap.fill",
             title: "Tap \"Trust\" on your iPhone",
             detail: "A message asks \"Trust This Computer?\". Tap Trust, then type your iPhone passcode. If you don't see it, you've already done this. Go to the next step."),
        Step(id: 3, symbol: "hammer.fill",
             title: "Open Xcode on this Mac, then wait",
             detail: "Open Xcode from your Applications folder. Leave your iPhone plugged in for about 2 minutes. This makes the Developer Mode switch show up on your iPhone. You can close Xcode afterwards."),
        Step(id: 4, symbol: "gearshape.fill",
             title: "On your iPhone, open Settings",
             detail: "Tap Privacy & Security. Scroll all the way to the bottom. Tap Developer Mode."),
        Step(id: 5, symbol: "togglepower",
             title: "Turn on the Developer Mode switch",
             detail: "Your iPhone asks to restart. Tap Restart. It turns off and back on by itself, which takes about a minute."),
        Step(id: 6, symbol: "checkmark.circle.fill",
             title: "Tap \"Turn On\" one last time",
             detail: "After it restarts, unlock your iPhone. A message asks if you want to turn on Developer Mode. Tap Turn On and type your passcode. That's it!"),
    ]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Turn on Developer Mode")
                        .font(.largeTitle.bold())
                    Text("A setting on your iPhone that lets this Mac change its location. You only do this once, and it takes about 5 minutes.")
                        .foregroundStyle(.secondary)
                }

                ForEach(steps) { step in
                    HStack(alignment: .top, spacing: 14) {
                        ZStack {
                            Circle().fill(Color.accentColor.opacity(0.15))
                            Text("\(step.id)").font(.title3.bold()).foregroundStyle(Color.accentColor)
                        }
                        .frame(width: 36, height: 36)
                        VStack(alignment: .leading, spacing: 4) {
                            Label(step.title, systemImage: step.symbol)
                                .font(.headline)
                            Text(step.detail)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text("Can't find Developer Mode in Settings?").font(.headline)
                    Text("Make sure your iPhone is still plugged in and unlocked, open Xcode again, and wait a little longer. Then close Settings on your iPhone and open it again.")
                        .fixedSize(horizontal: false, vertical: true)
                    Text("Want to turn it off later?").font(.headline).padding(.top, 6)
                    Text("Go back to Settings ▸ Privacy & Security ▸ Developer Mode and turn the switch off. Your iPhone restarts.")
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 12))
            }
            .padding(24)
        }
        .frame(minWidth: 460, idealWidth: 520, minHeight: 520, idealHeight: 680)
    }
}
