import SwiftUI

// Pieces that more than one widget is made of. How large everything is and
// where a line breaks is decided in WidgetFit.swift.

/// Words in a column that starts at the left.
private struct Column<Content: View>: View {
  @ViewBuilder let content: () -> Content

  var body: some View {
    VStack(alignment: .leading, spacing: 0, content: content)
  }
}

/// Small text below a title or a time.
private struct Detail: View {
  let text: String?
  let size: Double
  var lines = 1
  let color: Color

  var body: some View {
    if let text = text {
      Words(text, .text, size, lines: max(1, lines))
        .foregroundStyle(color)
        .padding(.top, CGFloat(WidgetSpace.near))
    }
  }
}

/// One thing in the smallest widget.
struct SmallCard: View {
  let text: SmallText
  let figure: String
  /// Not a bus, which everybody may see on a locked phone.
  let personal: Bool
  let look: Look

  private var small: Double { SmallText.note * text.scale }

  var body: some View {
    Column {
      HStack(alignment: .firstTextBaseline, spacing: 8) {
        Figure(figure, text.figure).foregroundStyle(look.ink)
        if let unit = text.words.unit, !text.below {
          Words(unit, .strong, small).foregroundStyle(look.ink2).padding(.vertical, -4)
        }
      }
      if let unit = text.words.unit, text.below {
        Words(unit, .strong, small)
          .foregroundStyle(look.ink2)
          .padding(.top, CGFloat(WidgetSpace.near))
      }
      if let title = text.words.title {
        Words(title, .serif, text.title, lines: text.titleLines)
          .foregroundStyle(look.ink)
          .padding(.top, CGFloat(SmallText.gap))
          .privacySensitive(personal)
      }
      Detail(text: text.words.note, size: small, lines: text.noteLines, color: look.ink2)
        .privacySensitive(personal)
    }
  }
}

/// There is nothing to list.
struct MessageCard: View {
  let text: MessageText
  let look: Look

  var body: some View {
    Column {
      Words(text.title, .serif, text.size, lines: text.titleLines).foregroundStyle(look.ink)
      Detail(text: text.detail, size: text.small, lines: text.detailLines, color: look.ink2)
    }
    .accessibilityElement(children: .combine)
  }
}

/// The thing that leads a larger widget: its time in a column of its own, and
/// beside that what it is.
struct LeadCard: View {
  let text: LeadText
  let column: Double
  let on: Bool
  let personal: Bool
  let look: Look

  private var meta: Double { LeadText.meta * text.scale }

  var body: some View {
    Column {
      if let top = text.top {
        HStack(spacing: 7) {
          if on { Circle().fill(look.sun).frame(width: 8, height: 8) }
          Words(top, .strong, meta).foregroundStyle(look.ink2)
        }
        .padding(.bottom, CGFloat(LeadText.headed))
      }
      HStack(alignment: .firstTextBaseline, spacing: 0) {
        Column {
          Figure(text.figure, text.figureSize).foregroundStyle(look.ink)
          Detail(text: text.unit, size: meta, color: look.ink2)
        }
        .frame(width: CGFloat(column), alignment: .leading)
        Column {
          Words(text.title, .serif, text.titleSize, lines: text.titleLines)
            .foregroundStyle(look.ink)
            .accented()
          Detail(text: text.detail, size: meta, lines: text.detailLines, color: look.ink2)
          Detail(text: text.after, size: meta, color: look.ink2)
        }
        .privacySensitive(personal)
      }
    }
  }
}

/// Rows whose figures stand in one column.
struct RowList: View {
  let rows: [PageText.Row]
  let column: Double
  let scale: Double
  let look: Look

  var body: some View {
    Column {
      ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
        if row.row.heading {
          Words(row.text.title, .strong, row.text.size)
            .foregroundStyle(look.ink2)
            .padding(.top, 9)
            .padding(.bottom, 1)
        } else {
          line(row.row, row.text)
        }
      }
    }
  }

  private func line(_ row: WidgetRow, _ text: RowText) -> some View {
    HStack(alignment: .firstTextBaseline, spacing: 0) {
      Words(row.figure, .serif, RowText.time * scale)
        .foregroundStyle(look.ink)
        .frame(width: CGFloat(column), alignment: .leading)
        .padding(.vertical, -3)
      Column {
        Words(text.title, .strong, text.size, lines: text.titleLines).foregroundStyle(look.ink)
        if let detail = text.detail {
          Words(detail, .text, LeadText.meta * scale, lines: max(1, text.detailLines))
            .foregroundStyle(look.ink2)
            .padding(.top, 2)
        }
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      .privacySensitive(row.personal)
    }
    .padding(.vertical, CGFloat(WidgetSpace.around))
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(Text(verbatim: row.speak))
    .opens(row.link)
  }
}
