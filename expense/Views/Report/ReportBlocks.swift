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

private struct ReportHeaderBlock: View {
    let header: ReportHeader

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(header.accountName)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(Theme.muted)
            Text(header.periodLabel)
                .font(.title.weight(.bold))
                .foregroundStyle(Theme.ink)
            Text("\(header.startDate) – \(header.endDate)")
                .font(.subheadline)
                .foregroundStyle(Theme.muted)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

private struct ReportFooter: View {
    let date: Date
    let usedModel: Bool

    var body: some View {
        VStack(spacing: 4) {
            Text("Generated \(date.formatted(date: .abbreviated, time: .shortened))")
            Text(usedModel ? "Generated on device with Apple Intelligence" : "Generated on device")
        }
        .font(.caption)
        .foregroundStyle(Theme.muted)
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .padding(.top, 4)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Headline and KPIs

private struct HeadlineCard: View {
    let text: String
    @Environment(\.reportPrinting) private var printing

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            GlyphTile(symbol: "sparkles", tint: .white, size: 40, filled: .white.opacity(0.18))
            Text(text)
                .font(.title3.weight(.semibold))
                .foregroundStyle(.white)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            LinearGradient(colors: [Theme.brandDeep, Theme.brandDeeper], startPoint: .topLeading, endPoint: .bottomTrailing),
            in: .rect(cornerRadius: Radius.card, style: .continuous)
        )
        .softShadow(radius: printing ? 0 : 18, y: printing ? 0 : 8)
        .accessibilityElement(children: .combine)
    }
}

private struct KPIGrid: View {
    let report: CurrencyReport

    var body: some View {
        let totals = report.payload.totals
        Grid(horizontalSpacing: 12, verticalSpacing: 12) {
            GridRow {
                tile("Total spent", totals.spentFormatted)
                tile("Transactions", report.txCount.formatted())
            }
            GridRow {
                tile("Average", totals.avgTx)
                deltaTile
            }
        }
    }

    private func tile(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.subheadline)
                .foregroundStyle(Theme.muted)
            Text(value)
                .font(.title3.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(Theme.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Theme.tile, in: .rect(cornerRadius: Radius.lg, style: .continuous))
        .accessibilityElement(children: .combine)
    }

    private var deltaTile: some View {
        let vs = report.payload.vsPreviousPeriod
        let (symbol, color, word): (String, Color, String) = switch vs.direction {
        case .up: ("arrow.up.right", Theme.accentText, "Up")
        case .down: ("arrow.down.right", Theme.positive, "Down")
        case .flat: ("equal", Theme.muted, "No change")
        }
        let percent = vs.deltaPercent.map { "\(abs($0))%" }

        return VStack(alignment: .leading, spacing: 4) {
            Text("vs previous")
                .font(.subheadline)
                .foregroundStyle(Theme.muted)
            HStack(spacing: 6) {
                Image(systemName: symbol)
                    .font(.headline.weight(.bold))
                    .accessibilityHidden(true)
                Text(percent ?? vs.deltaAmount)
                    .font(.title3.weight(.semibold))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            }
            .foregroundStyle(color)
            if percent != nil {
                Text(vs.deltaAmount)
                    .font(.caption)
                    .monospacedDigit()
                    .foregroundStyle(Theme.muted)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Theme.tile, in: .rect(cornerRadius: Radius.lg, style: .continuous))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Compared with the previous period")
        .accessibilityValue([word, percent, vs.deltaAmount].compactMap { $0 }.joined(separator: ", "))
    }
}

// MARK: - Charts

private struct TrendCard: View {
    let report: CurrencyReport
    let period: ReportPeriodKind
    @ScaledMetric(relativeTo: .body) private var height: CGFloat = 180
    @Environment(\.reportPrinting) private var printing
    @Environment(\.motion) private var motion
    @State private var drawn = false

    var body: some View {
        let progress = printing || drawn ? 1.0 : 0.0
        let points = report.chart.trend
        let unit: Calendar.Component = period == .year ? .month : .day
        let peak = report.payload.series?.peak

        SummaryCard("Spending trend") {
            if let peak {
                Text("Peak \(peak.label)")
                    .font(.subheadline)
                    .foregroundStyle(Theme.muted)
            }
        } content: {
            Chart(points) { point in
                BarMark(
                    x: .value("Date", point.date, unit: unit),
                    y: .value("Spent", Money.double(point.amountMinor) * progress)
                )
                .foregroundStyle(point.date == report.chart.peakDate ? Theme.brand : Theme.brand.opacity(0.35))
                .clipShape(.rect(cornerRadius: Radius.xxs, style: .continuous))
                .accessibilityLabel(point.label)
                .accessibilityValue(point.amountText)
            }
            .chartXAxis {
                AxisMarks(values: .stride(by: unit, count: period == .month ? 7 : 1)) {
                    AxisValueLabel(format: axisFormat, centered: true)
                        .foregroundStyle(Theme.muted)
                }
            }
            .chartYAxis {
                AxisMarks(position: .trailing, values: .automatic(desiredCount: 3)) {
                    AxisGridLine(stroke: StrokeStyle(lineWidth: 1, dash: [2, 5]))
                        .foregroundStyle(Theme.muted.opacity(0.35))
                    AxisValueLabel()
                        .foregroundStyle(Theme.muted)
                }
            }
            .chartYScale(domain: 0...max(points.map { Money.double($0.amountMinor) }.max() ?? 1, 1))
            .frame(height: height)
            .motion(Motion.smooth, value: progress)
            .onAppear { motion.perform(Motion.smooth) { drawn = true } }
            .accessibilityLabel("Spending trend in \(report.currency)")
            .accessibilityValue(peak.map { "Peak \($0.label), \($0.amount)" } ?? "")
        }
    }

    private var axisFormat: Date.FormatStyle {
        switch period {
        case .week: .dateTime.weekday(.narrow)
        case .month: .dateTime.day()
        case .year: .dateTime.month(.narrow)
        }
    }
}

private struct ShareRow: View {
    let share: ReportChartData.Share
    let fraction: Double
    let color: Color
    let detail: String

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(share.name)
                    .font(.body.weight(.medium))
                    .foregroundStyle(Theme.ink)
                    .lineLimit(2)
                Spacer(minLength: 8)
                Text(share.amountText)
                    .font(.body.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(Theme.ink)
            }
            Capsule()
                .fill(Theme.muted.opacity(0.15))
                .frame(height: 8)
                .overlay(alignment: .leading) {
                    GeometryReader { proxy in
                        Capsule()
                            .fill(color)
                            .frame(width: max(8, proxy.size.width * fraction))
                    }
                }
            Text(detail)
                .font(.caption)
                .foregroundStyle(Theme.muted)
        }
        .padding(.vertical, 8)
        .accessibilityElement(children: .combine)
    }
}

private struct ShareList: View {
    let shares: [ReportChartData.Share]
    let color: (Int) -> Color
    let detail: (ReportChartData.Share) -> String

    var body: some View {
        let maxValue = max(shares.map(\.amountMinor).max() ?? 1, 1)
        VStack(spacing: 0) {
            ForEach(Array(shares.enumerated()), id: \.element.id) { index, share in
                ShareRow(
                    share: share,
                    fraction: Double(share.amountMinor) / Double(maxValue),
                    color: color(index),
                    detail: detail(share)
                )
                if index < shares.count - 1 { HairlineDivider() }
            }
        }
    }
}

private func purchases(_ count: Int) -> String {
    count == 1 ? "1 purchase" : "\(count) purchases"
}

private struct CategoryCard: View {
    let report: CurrencyReport

    var body: some View {
        SummaryCard("By category") {
            ShareList(shares: report.chart.categories, color: { Theme.chart($0) }) {
                "\($0.sharePercent)% · \(purchases($0.count))"
            }
        }
    }
}

private struct SellersCard: View {
    let report: CurrencyReport

    var body: some View {
        SummaryCard("Top sellers") {
            ShareList(shares: report.chart.sellers, color: { _ in Theme.brand }) { purchases($0.count) }
        }
    }
}

private struct OtherCurrenciesCard: View {
    let others: [OtherCurrencySpend]

    var body: some View {
        SummaryCard("Other currencies") {
            VStack(alignment: .leading, spacing: 10) {
                Text("You also spent in \(others.count == 1 ? "another currency" : "other currencies") in this period. These amounts aren't included above.")
                    .font(.subheadline)
                    .foregroundStyle(Theme.muted)
                VStack(spacing: 0) {
                    ForEach(Array(others.enumerated()), id: \.element.id) { index, item in
                        HStack(alignment: .firstTextBaseline) {
                            Text(item.currency)
                                .font(.body.weight(.medium))
                                .foregroundStyle(Theme.ink)
                            Text(purchases(item.count))
                                .font(.caption)
                                .foregroundStyle(Theme.muted)
                            Spacer(minLength: 8)
                            Text(item.spentText)
                                .font(.body.weight(.semibold))
                                .monospacedDigit()
                                .foregroundStyle(Theme.ink)
                        }
                        .padding(.vertical, 8)
                        .accessibilityElement(children: .combine)
                        if index < others.count - 1 { HairlineDivider() }
                    }
                }
            }
        }
    }
}

// MARK: - Text

private struct InsightTextCard: View {
    let narrative: ReportNarrative

    var body: some View {
        SummaryCard("Insights") {
            VStack(alignment: .leading, spacing: 16) {
                row("chart.pie", "Categories", narrative.topCategoryInsight)
                row("storefront", "Sellers", narrative.topSellersInsight)
                if let trend = narrative.trendInsight {
                    row("chart.bar", "Trend", trend)
                }
            }
        }
    }

    private func row(_ symbol: String, _ title: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 14) {
            GlyphTile(symbol: symbol, tint: .black, size: 36, shape: .rounded, filled: Theme.pale)
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Theme.muted)
                Text(text)
                    .font(.body)
                    .foregroundStyle(Theme.ink)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
    }
}

private struct NoteListCard: View {
    let title: String
    let subtitle: String
    let symbol: String
    let fill: Color
    let items: [ReportInsight]

    var body: some View {
        SummaryCard(title) {
            VStack(alignment: .leading, spacing: 14) {
                Text(subtitle)
                    .font(.subheadline)
                    .foregroundStyle(Theme.muted)
                ForEach(items) { item in
                    HStack(alignment: .top, spacing: 14) {
                        GlyphTile(symbol: symbol, tint: .black, size: 30, shape: .rounded, filled: fill)
                        Text(item.text)
                            .font(.body)
                            .foregroundStyle(Theme.ink)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }
}

private struct BalanceCard: View {
    let report: CurrencyReport
    let title: String

    var body: some View {
        if let balance = report.payload.balance {
            let start = report.chart.balanceStartMinor ?? 0
            let end = report.chart.balanceEndMinor ?? 0
            SummaryCard(title) {
                Text(balance.change)
                    .font(.subheadline.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(end < start ? Theme.accentText : (end > start ? Theme.positive : Theme.muted))
            } content: {
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    value("Start", balance.start)
                    Image(systemName: "arrow.forward")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(Theme.muted)
                        .flipsForRightToLeftLayoutDirection(true)
                        .accessibilityHidden(true)
                    value("End", balance.end)
                }
            }
            .accessibilityElement(children: .combine)
        }
    }

    private func value(_ label: String, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label)
                .font(.caption)
                .foregroundStyle(Theme.muted)
            Text(text)
                .font(.title3.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(Theme.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
