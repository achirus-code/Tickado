import Foundation

/// Einstellungen in UserDefaults.
@MainActor
final class Prefs {
    static let shared = Prefs()
    private let d = UserDefaults.standard

    private init() {
        d.register(defaults: [
            "baseCurrency": "usd",
            "colorTheme": ColorTheme.greenRed.rawValue,
            "showChange": true,
            "precisionDigits": 3,
            "tickerMode": TickerMode.all.rawValue,
            "coinSigns": true,
            "currencySign": false,
            "changeInBar": false,
            "changeOnly": false,
            "abbreviate": false,
            "refreshInterval": 60,
            "apiKeyKind": APIKeyKind.demo.rawValue,
            "tickerIDs": ["bitcoin", "ethereum"],
        ])
        L10n.apply(language)
    }

    /// Sprache der Oberfläche; nil = wie das System.
    var language: String? {
        get { d.string(forKey: "language") }
        set {
            d.set(newValue, forKey: "language")
            L10n.apply(newValue)
        }
    }

    /// Im Menü angezeigte Coins (Tab "Assets"). Wird bei jedem Zeichnen gebraucht, deshalb nur einmal dekodiert.
    var selectedCoins: [Coin] {
        get {
            if let cachedSelection { return cachedSelection }
            let coins = d.data(forKey: "selectedCoins")
                .flatMap { try? JSONDecoder().decode([Coin].self, from: $0) } ?? Coin.defaults
            cachedSelection = coins
            return coins
        }
        set {
            cachedSelection = newValue
            d.set(try? JSONEncoder().encode(newValue), forKey: "selectedCoins")
        }
    }
    private var cachedSelection: [Coin]?

    /// In der Menüleiste angezeigte Coins (Häkchen im Menü).
    var tickerIDs: [String] {
        get { d.stringArray(forKey: "tickerIDs") ?? [] }
        set { d.set(newValue, forKey: "tickerIDs") }
    }

    var baseCurrency: String {
        get { d.string(forKey: "baseCurrency") ?? "usd" }
        set { d.set(newValue, forKey: "baseCurrency") }
    }

    var colorTheme: ColorTheme {
        get { ColorTheme(rawValue: d.string(forKey: "colorTheme") ?? "") ?? .greenRed }
        set { d.set(newValue.rawValue, forKey: "colorTheme") }
    }

    var showChange: Bool {
        get { d.bool(forKey: "showChange") }
        set { d.set(newValue, forKey: "showChange") }
    }

    /// Signifikante Stellen (84.150 · 1,53 · 0,0398 bei 3).
    var precisionDigits: Int {
        get { d.integer(forKey: "precisionDigits") }
        set { d.set(newValue, forKey: "precisionDigits") }
    }

    var tickerMode: TickerMode {
        get { TickerMode(rawValue: d.string(forKey: "tickerMode") ?? "") ?? .all }
        set { d.set(newValue.rawValue, forKey: "tickerMode") }
    }

    var coinSigns: Bool {
        get { d.bool(forKey: "coinSigns") }
        set { d.set(newValue, forKey: "coinSigns") }
    }

    var currencySign: Bool {
        get { d.bool(forKey: "currencySign") }
        set { d.set(newValue, forKey: "currencySign") }
    }

    var changeInBar: Bool {
        get { d.bool(forKey: "changeInBar") }
        set { d.set(newValue, forKey: "changeInBar") }
    }

    /// Zweite Währung als eigene Spalte im Menü (nil = keine).
    var secondCurrency: String? {
        get { d.string(forKey: "secondCurrency") }
        set { d.set(newValue, forKey: "secondCurrency") }
    }

    /// Krypto-Änderung seit 00:00 Ortszeit statt der letzten 24 h (Yahoo-Werte rechnen immer zum Vortagesschluss).
    var dailyChange: Bool {
        get { d.bool(forKey: "dailyChange") }
        set { d.set(newValue, forKey: "dailyChange") }
    }

    /// Menüleiste zeigt nur die Änderung, keinen Kurs.
    var changeOnly: Bool {
        get { d.bool(forKey: "changeOnly") }
        set { d.set(newValue, forKey: "changeOnly") }
    }

    var abbreviate: Bool {
        get { d.bool(forKey: "abbreviate") }
        set { d.set(newValue, forKey: "abbreviate") }
    }

    /// Sekunden zwischen zwei Abfragen.
    var refreshInterval: Int {
        get { max(d.integer(forKey: "refreshInterval"), 15) }
        set { d.set(newValue, forKey: "refreshInterval") }
    }

    var metalUnit: MetalUnit {
        get { MetalUnit(rawValue: d.string(forKey: "metalUnit") ?? "") ?? .troyOunce }
        set { d.set(newValue.rawValue, forKey: "metalUnit") }
    }

    /// Trade Republic: Positionen, Guthaben und Zeitpunkt der letzten Synchronisierung.
    var trHoldings: [TRHolding] {
        get { d.data(forKey: "trHoldings").flatMap { try? JSONDecoder().decode([TRHolding].self, from: $0) } ?? [] }
        set { d.set(try? JSONEncoder().encode(newValue), forKey: "trHoldings") }
    }

    var trCash: Double? {
        get { d.object(forKey: "trCash") as? Double }
        set { d.set(newValue, forKey: "trCash") }
    }

    var trSyncDate: Date? {
        get { d.object(forKey: "trSyncDate") as? Date }
        set { d.set(newValue, forKey: "trSyncDate") }
    }

    /// Depot-Untermenü zeigt hinter der Tagesänderung auch das Gesamtergebnis seit Kauf.
    var trShowTotal: Bool {
        get { d.bool(forKey: "trShowTotal") }
        set { d.set(newValue, forKey: "trShowTotal") }
    }

    /// Depotkennzahlen mit Häkchen für die Menüleiste (`DepotTicker.rawValue`).
    var trTickerItems: [String] {
        get { d.stringArray(forKey: "trTickerItems") ?? [] }
        set { d.set(newValue, forKey: "trTickerItems") }
    }

    var apiKeyKind: APIKeyKind {
        get { APIKeyKind(rawValue: d.string(forKey: "apiKeyKind") ?? "") ?? .demo }
        set { d.set(newValue.rawValue, forKey: "apiKeyKind") }
    }
}
