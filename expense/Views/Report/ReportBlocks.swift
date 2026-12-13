//  ReportBlocks.swift
//  expense

import Charts
import SwiftUI

extension EnvironmentValues {
    @Entry var reportPrinting = false
}

enum ReportBlock: Hashable, Identifiable {
    case header
    case currency(Int)
    case headline(Int)
    case kpis(Int)
    case trend(Int)
    case categories(Int)
    case sellers(Int)
    case insights(Int)
    case notes(Int)
    case attention(Int)
    case balance(Int)
    case otherCurrencies
    case footer

    var id: Self { self }

    static func blocks(for result: SpendingReportResult) -> [ReportBlock] {
        var blocks: [ReportBlock] = [.header]
        for (index, section) in result.sections.enumerated() {
            if result.sections.count > 1 { blocks.append(.currency(index)) }
            blocks += [.headline(index), .kpis(index)]
            if section.report.hasTrend { blocks.append(.trend(index)) }
            blocks.append(.categories(index))
            if !section.report.chart.sellers.isEmpty { blocks.append(.sellers(index)) }
            blocks.append(.insights(index))
            if !section.narrative.patterns.isEmpty { blocks.append(.notes(index)) }
            if !section.narrative.attention.isEmpty { blocks.append(.attention(index)) }
            if section.report.payload.balance != nil { blocks.append(.balance(index)) }
        }
        if !result.others.isEmpty { blocks.append(.otherCurrencies) }
        blocks.append(.footer)
        return blocks
    }
}

struct ReportBlockView: View {
    let block: ReportBlock
    let result: SpendingReportResult

    var body: some View {
        switch block {
        case .header:
            ReportHeaderBlock(header: result.header)
        case .currency(let index):
            Text(result.sections[index].report.currency)
                .font(.title2.weight(.bold))
                .foregroundStyle(Theme.ink)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, 8)
                .accessibilityAddTraits(.isHeader)
        case .headline(let index):
            HeadlineCard(text: result.sections[index].narrative.headline)
        case .kpis(let index):
            KPIGrid(report: result.sections[index].report)
        case .trend(let index):
            TrendCard(report: result.sections[index].report, period: result.request.kind)
        case .categories(let index):
            CategoryCard(report: result.sections[index].report)
        case .sellers(let index):
            SellersCard(report: result.sections[index].report)
        case .insights(let index):
            InsightTextCard(narrative: result.sections[index].narrative)
        case .notes(let index):
            NoteListCard(title: "What stands out", subtitle: "Habits in this period's spending.", symbol: "lightbulb", fill: Theme.pale, items: result.sections[index].narrative.patterns)
        case .attention(let index):
            NoteListCard(title: "Worth a look", subtitle: "Changes you may want to check.", symbol: "exclamationmark", fill: Theme.accent, items: result.sections[index].narrative.attention)
        case .balance(let index):
            BalanceCard(report: result.sections[index].report, title: result.balanceLabel)
        case .otherCurrencies:
            OtherCurrenciesCard(others: result.others)
        case .footer:
            ReportFooter(date: result.generatedAt, usedModel: result.usedModel)
        }
    }
}

// MARK: - Header and footer
