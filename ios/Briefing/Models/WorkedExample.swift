import Foundation

// "Do the math": two small worked examples on the company card, calculated
// from the SEC numbers in the feed. Only numbers SEC reported are used. If an
// input is missing, that example is simply left out (never estimated).
struct WorkedExample: Identifiable, Equatable {
    let id: String
    let title: String       // "Operating margin"
    let formula: String     // "Operating income ÷ Revenue"
    let working: String     // "$9.3B ÷ $254.5B = 3.7%"
    let meaning: String     // what the answer tells you, in plain English
}

extension SecNumbers {
    /// The examples we can calculate from this filing (0, 1 or 2).
    var workedExamples: [WorkedExample] {
        [operatingMarginExample, debtVersusCashExample].compactMap { $0 }
    }

    /// Operating margin = operating income ÷ revenue.
    var operatingMarginExample: WorkedExample? {
        guard let income = operatingIncome, let revenue, revenue > 0 else { return nil }
        let margin = income / revenue
        let cents = Int((abs(margin) * 100).rounded())
        let meaning = margin >= 0
            ? "Out of every $1 of sales, about \(cents)¢ is left after paying to run the business (before interest and taxes)."
            : "It lost about \(cents)¢ on every $1 of sales before interest and taxes."
        return WorkedExample(
            id: "margin",
            title: "Operating margin",
            formula: "Operating income ÷ Revenue",
            working: "\(Money.short(income, decimals: 2)) ÷ \(Money.short(revenue, decimals: 2)) = \(Self.percent(margin))",
            meaning: meaning)
    }

    /// Debt compared with cash: debt − cash = net debt.
    /// Uses total debt when SEC gave both parts; otherwise long-term debt, labelled as such.
    var debtVersusCashExample: WorkedExample? {
        guard let cash else { return nil }
        let (debt, name): (Double, String)
        if let totalDebt {
            (debt, name) = (totalDebt, "Total debt")
        } else if let longTermDebt {
            (debt, name) = (longTermDebt, "Long-term debt")
        } else {
            return nil
        }
        let net = debt - cash
        let meaning: String
        if net <= 0 {
            meaning = "It has more cash than debt: it could pay off all of it today and still have \(Money.short(-net)) left."
        } else if cash > 0 {
            let times = (debt / cash).formatted(.number.precision(.fractionLength(1)))
            meaning = "\(name) is \(times)× its cash. Paying it all off would take \(Money.short(net)) more than it has in the bank."
        } else {
            meaning = "It reported no cash, so all \(Money.short(debt)) of debt would have to come from future earnings or new money."
        }
        return WorkedExample(
            id: "debt",
            title: "Debt vs. cash",
            formula: "\(name) − Cash = Net debt",
            working: "\(Money.short(debt, decimals: 2)) − \(Money.short(cash, decimals: 2)) = \(Money.short(net, decimals: 2))",
            meaning: meaning)
    }

    /// 0.0365 -> "3.7%"
    static func percent(_ value: Double) -> String {
        (value * 100).formatted(.number.precision(.fractionLength(1))) + "%"
    }
}
