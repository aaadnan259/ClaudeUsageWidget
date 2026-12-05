import Foundation

/// The words that separate this Mac's Claude Code activity from the account-wide limits.
/// The Windows app says the same, with "PC" (rust/src/ui/card_extra.rs).
public enum ActivityLabels {
    public static let heading = "CLAUDE CODE ON THIS MAC"
    public static let note = "Local estimate · claude.ai and other devices not included"
    /// The stat tiles' tooltip.
    public static let tip = """
    Claude Code on this Mac only, estimated from its local logs: input + output + cache-write tokens \
    (cache reads excluded). Responses = model responses, including tool steps. Tokens/min = average \
    over the last 10 minutes. These are not Anthropic's figures. The limits above cover your whole \
    account: claude.ai, the Claude apps and Claude Code on any device. That's why they can rise while \
    this stays the same.
    """
}
