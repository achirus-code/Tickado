import AppKit

/// Zeichnet Ticker und Menüzeilen. Wird von der Menüleiste und von der Vorschau im Settings-Fenster genutzt.
@MainActor
struct TickerRenderer {
    let quotes: [String: Quote]
    /// Kurse von vor diesem Zeitpunkt gelten als veraltet (grau). Pro Kurs, weil eine Quelle allein ausfallen kann.
    let staleBefore: Date
    /// Trade-Republic-Depot für die Kennzahlen `DepotTicker` in der Menüleiste.
    var depot: TRPortfolio? = nil
    /// Kurs Basis- → zweite Währung (`Prefs.secondCurrency`) für die Zusatzspalte im Menü.
    var secondRate: Double? = nil

    private var prefs: Prefs { .shared }

    /// Zweite Währung, wenn gewählt, verschieden von der Basis und ihr Kurs bekannt.
    private var second: (code: String, rate: Double)? {
        guard let code = prefs.secondCurrency, code != prefs.baseCurrency, let secondRate else { return nil }
        return (code, secondRate)
    }

    /// Breite der Zusatzspalte in Zeichen; die Änderung rückt um so viel nach rechts.
    private var secondWidth: Int { second == nil ? 0 : 11 }

    /// Menüleistenwert einer Depotkennzahl: Betrag in ganzen Euro, bei "nur Änderung" die Prozentzahl.
    private func depotLine(_ item: DepotTicker) -> (value: String, change: Double?, stale: Bool) {
        guard let depot else { return ("…", nil, true) }
        let figures = item.figures(in: depot)
        let stale = depot.updated < staleBefore
        let value: String
        if prefs.changeOnly {
            value = figures.percent.map { barChange($0, stale: stale) } ?? "—"
        } else if let amount = figures.amount {
            value = figures.signed
                ? unsigned(PriceFormat.signedEuro(amount, decimals: 0, abbreviate: prefs.abbreviate), change: figures.percent, stale: stale)
                : PriceFormat.price(amount, currency: "eur", digits: 0, abbreviate: prefs.abbreviate, fixedDecimals: 0)
        } else {
            value = "—"
        }
        return (value, figures.percent, stale)
    }

    /// Prozentänderung für die Menüleiste: ohne Vorzeichen, wenn schon die Farbe die Richtung zeigt (Wunsch des Nutzers).
    private func barChange(_ change: Double, stale: Bool) -> String {
        unsigned(PriceFormat.change(change), change: change, stale: stale)
    }

    /// Entfernt das führende "+"/"−", sobald der Wert eingefärbt ist (nicht grau, kein Monochrom).
    private func unsigned(_ text: String, change: Double?, stale: Bool) -> String {
        guard !stale, change != nil, prefs.colorTheme != .monochrome, text.hasPrefix("+") || text.hasPrefix("−") else { return text }
        return String(text.dropFirst())
    }

    private func isStale(_ quote: Quote) -> Bool { quote.updated < staleBefore }

    /// Aktien und ETFs mit festen 2 Nachkommastellen, sonst signifikante Stellen.
    func formattedPrice(_ quote: Quote, of coin: Coin, currencySign: Bool = true, abbreviate: Bool = false) -> String {
        let fixed = coin.kind.isListed && abs(quote.price) >= 1 ? 2 : nil
        return PriceFormat.price(quote.price, currency: prefs.baseCurrency, digits: prefs.precisionDigits,
                                 currencySign: currencySign, abbreviate: abbreviate, fixedDecimals: fixed)
    }

    func tickerTitle(for coins: [Coin]) -> NSAttributedString {
        // Etwas kleiner als die Menüleistenschrift (13 → 12,3 pt), pixelgenau wie das Vorbild.
        let size = NSFont.menuBarFont(ofSize: 0).pointSize - 0.7
        let font = NSFont.monospacedDigitSystemFont(ofSize: size, weight: .regular)
        let green = NSFont.monospacedDigitSystemFont(ofSize: size - 0.5, weight: .regular)
        let small = NSFont.monospacedDigitSystemFont(ofSize: size - 2, weight: .regular)

        let title = NSMutableAttributedString()
        for (index, coin) in coins.enumerated() {
            if index > 0 { title.append(NSAttributedString(string: "   ", attributes: [.font: font])) }

            let symbol = coin.displaySymbol
            let label = prefs.coinSigns ? (CoinSigns.sign(for: coin.id) ?? symbol) : symbol
            title.append(NSAttributedString(string: label + " ", attributes: [.font: font, .foregroundColor: NSColor.labelColor]))

            if let item = DepotTicker(rawValue: coin.id) {
                let line = depotLine(item)
                let color = line.stale ? NSColor.secondaryLabelColor : prefs.colorTheme.color(for: line.change)
                let valueFont = !line.stale && prefs.colorTheme.isGreen(for: line.change) ? green : font
                title.append(NSAttributedString(string: line.value, attributes: [.font: valueFont, .foregroundColor: color]))
                if prefs.changeInBar, !prefs.changeOnly, let change = line.change {
                    title.append(NSAttributedString(string: " " + barChange(change, stale: line.stale),
                                                    attributes: [.font: small, .foregroundColor: color]))
                }
                continue
            }

            guard let quote = quotes[coin.id] else {
                title.append(NSAttributedString(string: "…", attributes: [.font: font, .foregroundColor: NSColor.secondaryLabelColor]))
                continue
            }
            let stale = isStale(quote)
            let color = stale ? NSColor.secondaryLabelColor : prefs.colorTheme.color(for: quote.change24h)
            let priceFont = !stale && prefs.colorTheme.isGreen(for: quote.change24h) ? green : font
            // Nur Änderung: steht in voller Größe an der Stelle des Kurses
            let price = prefs.changeOnly
                ? quote.change24h.map { barChange($0, stale: stale) } ?? "—"
                : formattedPrice(quote, of: coin, currencySign: prefs.currencySign, abbreviate: prefs.abbreviate)
            title.append(NSAttributedString(string: price, attributes: [.font: priceFont, .foregroundColor: color]))

            if prefs.changeInBar, !prefs.changeOnly, let change = quote.change24h {
                title.append(NSAttributedString(string: " " + barChange(change, stale: stale),
                                                attributes: [.font: small, .foregroundColor: color]))
            }
        }
        // Ganzen Ticker 1 px (0,5 pt @2x) tiefer setzen.
        title.addAttribute(.baselineOffset, value: -0.5, range: NSRange(location: 0, length: title.length))
        return title
    }

    /// Kompakte Ansicht: je zwei Werte untereinander, dahinter ▲/▼.
    /// Als Bild gezeichnet, weil ein Status-Button nur einzeilige Titel sauber darstellt.
    func stackedImage(for coins: [Coin]) -> NSImage {
        struct Line {
            let label: String
            let value: String
            let change: Double?
            let color: NSColor
        }

        let font = NSFont.monospacedDigitSystemFont(ofSize: 9, weight: .regular)
        let lineHeight = ceil(font.ascender - font.descender)
        let height = max(NSStatusBar.system.thickness, lineHeight * 2)

        let lines = coins.map { coin -> Line in
            let symbol = coin.displaySymbol
            let label = prefs.coinSigns ? (CoinSigns.sign(for: coin.id) ?? symbol) : symbol
            if let item = DepotTicker(rawValue: coin.id) {
                let line = depotLine(item)
                var value = line.value
                if prefs.changeInBar, !prefs.changeOnly, let change = line.change { value += " " + barChange(change, stale: line.stale) }
                let color = line.stale ? NSColor.secondaryLabelColor : prefs.colorTheme.color(for: line.change)
                return Line(label: label, value: value, change: line.stale ? nil : line.change, color: color)
            }
            guard let quote = quotes[coin.id] else {
                return Line(label: label, value: "…", change: nil, color: .secondaryLabelColor)
            }
            let stale = isStale(quote)
            var value: String
            if prefs.changeOnly {
                value = quote.change24h.map { barChange($0, stale: stale) } ?? "—"
            } else {
                value = formattedPrice(quote, of: coin, currencySign: prefs.currencySign, abbreviate: prefs.abbreviate)
                if prefs.changeInBar, let change = quote.change24h { value += " " + barChange(change, stale: stale) }
            }
            let color = stale ? NSColor.secondaryLabelColor : prefs.colorTheme.color(for: quote.change24h)
            return Line(label: label, value: value, change: stale ? nil : quote.change24h, color: color)
        }
        let columns = stride(from: 0, to: lines.count, by: 2).map { Array(lines[$0..<min($0 + 2, lines.count)]) }

        func width(_ text: String) -> CGFloat { ceil((text as NSString).size(withAttributes: [.font: font]).width) }
        let labelGap: CGFloat = 3, arrowGap: CGFloat = 2, arrowWidth: CGFloat = 6, columnGap: CGFloat = 9
        let layouts = columns.map { column in
            (label: column.map { width($0.label) }.max() ?? 0, value: column.map { width($0.value) }.max() ?? 0)
        }
        let columnWidths = layouts.map { $0.label + labelGap + $0.value + arrowGap + arrowWidth }
        let totalWidth = columnWidths.reduce(0, +) + columnGap * CGFloat(max(columns.count - 1, 0))

        let image = NSImage(size: NSSize(width: ceil(totalWidth), height: height), flipped: true) { _ in
            var x: CGFloat = 0
            let top = floor((height - lineHeight * 2) / 2)
            for (index, column) in columns.enumerated() {
                let layout = layouts[index]
                for (row, line) in column.enumerated() {
                    // Einzelner Wert in der letzten Spalte: vertikal zentriert
                    let y = column.count == 1 ? floor((height - lineHeight) / 2) : top + CGFloat(row) * lineHeight
                    (line.label as NSString).draw(at: NSPoint(x: x, y: y),
                                                  withAttributes: [.font: font, .foregroundColor: NSColor.labelColor])
                    let valueX = x + layout.label + labelGap + layout.value - width(line.value)
                    (line.value as NSString).draw(at: NSPoint(x: valueX, y: y),
                                                  withAttributes: [.font: font, .foregroundColor: line.color])

                    // Pfeil als Dreieck, mittig auf Höhe der Ziffern
                    guard let change = line.change, change != 0 else { continue }
                    let ax = x + layout.label + labelGap + layout.value + arrowGap
                    let midY = y + font.ascender - font.capHeight / 2
                    let arrow = NSBezierPath()
                    if change > 0 {
                        arrow.move(to: NSPoint(x: ax, y: midY + 2.5))
                        arrow.line(to: NSPoint(x: ax + arrowWidth, y: midY + 2.5))
                        arrow.line(to: NSPoint(x: ax + arrowWidth / 2, y: midY - 2.5))
                    } else {
                        arrow.move(to: NSPoint(x: ax, y: midY - 2.5))
                        arrow.line(to: NSPoint(x: ax + arrowWidth, y: midY - 2.5))
                        arrow.line(to: NSPoint(x: ax + arrowWidth / 2, y: midY + 2.5))
                    }
                    arrow.close()
                    line.color.setFill()
                    arrow.fill()
                }
                x += columnWidths[index] + columnGap
            }
            return true
        }
        image.isTemplate = false
        image.accessibilityDescription = lines.map { "\($0.label) \($0.value)" }.joined(separator: ", ")
        return image
    }

    /// "BTC   Bitcoin      84.150 $   +0.2%" in Monospace mit Tab-Spalten.
    func rowTitle(for coin: Coin) -> NSAttributedString {
        // Menlo 12 pt, kompakte Spalten: Name ab Zeichen 7, Preis rechtsbündig bis 28, Änderung bis 36.
        let font = NSFont(name: "Menlo-Regular", size: 12) ?? .monospacedSystemFont(ofSize: 12, weight: .regular)
        let w = ("0" as NSString).size(withAttributes: [.font: font]).width
        let nameX = 7 * w
        let priceRight = 28 * w
        let secondRight = CGFloat(28 + secondWidth) * w
        let changeRight = CGFloat(36 + secondWidth) * w

        let paragraph = NSMutableParagraphStyle()
        paragraph.tabStops = [
            NSTextTab(textAlignment: .left, location: nameX),
            NSTextTab(textAlignment: .right, location: priceRight),
        ] + (second == nil ? [] : [NSTextTab(textAlignment: .right, location: secondRight)]) + [
            NSTextTab(textAlignment: .right, location: changeRight),
        ]
        let base: [NSAttributedString.Key: Any] = [.font: font, .paragraphStyle: paragraph, .foregroundColor: NSColor.labelColor]

        let name = coin.kind == .metal ? "\(coin.displayName)/\(prefs.metalUnit.shortTitle)" : coin.displayName
        let price = quotes[coin.id].map { formattedPrice($0, of: coin) }
        // Name nur so lang, dass er nicht in die Preisspalte läuft.
        let nameLength = max(20 - (price?.count ?? 1), 6)
        let title = NSMutableAttributedString(
            string: "\(truncate(coin.displaySymbol, 6))\t\(truncate(name, nameLength))\t", attributes: base)

        guard let quote = quotes[coin.id], let price else {
            var dim = base
            dim[.foregroundColor] = NSColor.secondaryLabelColor
            title.append(NSAttributedString(string: "—", attributes: dim))
            return title
        }

        let stale = isStale(quote)
        var colored = base
        colored[.foregroundColor] = stale ? NSColor.secondaryLabelColor : prefs.colorTheme.color(for: quote.change24h)
        if !stale, prefs.colorTheme.isGreen(for: quote.change24h) {
            colored[.font] = NSFont(name: "Menlo-Regular", size: 11.5) ?? font
        }
        title.append(NSAttributedString(string: price, attributes: colored))
        if let second {
            let fixed = coin.kind.isListed && abs(quote.price) >= 1 ? 2 : nil
            let converted = PriceFormat.price(quote.price * second.rate, currency: second.code, digits: prefs.precisionDigits,
                                              fixedDecimals: fixed)
            title.append(NSAttributedString(string: "\t" + converted, attributes: colored))
        }
        if prefs.showChange, let change = quote.change24h {
            title.append(NSAttributedString(string: "\t" + PriceFormat.change(change), attributes: colored))
        }
        return title
    }

    /// Depotzeile im selben Raster wie `rowTitle`: Name ab Spalte 0, Wert in Euro rechtsbündig bis 28, Änderung bis 36.
    /// `extraWidth` verbreitert die Namensspalte (im Untermenü, das nicht an die Kurszeilen gebunden ist).
    /// `totalColumn`: ganz rechts (bis 47) das Gesamtergebnis `total` mit "Σ", die Tagesänderung bleibt davor bei 36.
    func depotRowTitle(_ name: String, value: Double?, change: Double?, stale: Bool, extraWidth: Int = 0,
                       signed: Bool = false, totalColumn: Bool = false, total: Double? = nil) -> NSAttributedString {
        let font = NSFont(name: "Menlo-Regular", size: 12) ?? .monospacedSystemFont(ofSize: 12, weight: .regular)
        let w = ("0" as NSString).size(withAttributes: [.font: font]).width
        let paragraph = NSMutableParagraphStyle()
        paragraph.tabStops = [
            NSTextTab(textAlignment: .right, location: CGFloat(28 + extraWidth) * w),
            NSTextTab(textAlignment: .right, location: CGFloat(36 + (totalColumn ? 0 : secondWidth) + extraWidth) * w),
        ] + (totalColumn ? [NSTextTab(textAlignment: .right, location: CGFloat(47 + extraWidth) * w)] : [])
        let base: [NSAttributedString.Key: Any] = [.font: font, .paragraphStyle: paragraph, .foregroundColor: NSColor.labelColor]

        let amount = value.map {
            signed ? PriceFormat.signedEuro($0, decimals: 2) : PriceFormat.price($0, currency: "eur", digits: 0, fixedDecimals: 2)
        }
        let nameLength = max(27 + extraWidth - (amount?.count ?? 1), 6)
        let title = NSMutableAttributedString(string: truncate(name, nameLength) + "\t", attributes: base)
        guard let amount else {
            var dim = base
            dim[.foregroundColor] = NSColor.secondaryLabelColor
            title.append(NSAttributedString(string: "—", attributes: dim))
            return title
        }
        func colored(_ change: Double?) -> [NSAttributedString.Key: Any] {
            var attributes = base
            attributes[.foregroundColor] = stale ? NSColor.secondaryLabelColor : prefs.colorTheme.color(for: change)
            if !stale, prefs.colorTheme.isGreen(for: change) {
                attributes[.font] = NSFont(name: "Menlo-Regular", size: 11.5) ?? font
            }
            return attributes
        }
        // "Gewinn gesamt" hat keine Tagesänderung, sein Betrag folgt der Farbe des Gesamtergebnisses.
        title.append(NSAttributedString(string: amount, attributes: colored(signed ? change ?? total : change)))
        let shownChange = prefs.showChange ? change : nil
        if let shownChange {
            title.append(NSAttributedString(string: "\t" + PriceFormat.change(shownChange), attributes: colored(shownChange)))
        }
        if totalColumn, let total {
            // Ohne Tagesänderung deren Spalte überspringen
            title.append(NSAttributedString(string: (shownChange == nil ? "\t\t" : "\t") + "Σ " + PriceFormat.change(total),
                                            attributes: colored(total)))
        }
        return title
    }

    private func truncate(_ text: String, _ length: Int) -> String {
        text.count > length ? String(text.prefix(length - 1)) + "…" : text
    }
}
