import Foundation

/// The card's remembered view, in state.json under the same key as on Windows. Other
/// keys in the file are kept.
public enum CardState {
    private static func object(_ url: URL) -> [String: Any] {
        guard let data = try? Data(contentsOf: url),
              let o = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        else { return [:] }
        return o
    }

    public static func loadView(from url: URL) -> String {
        object(url)["view"] as? String == "bars" ? "bars" : "rings"
    }

    public static func saveView(_ view: String, to url: URL) {
        var o = object(url)
        o["view"] = view
        guard let data = try? JSONSerialization.data(withJSONObject: o, options: [.prettyPrinted, .sortedKeys]) else { return }
        try? data.write(to: url, options: .atomic)
    }
}
