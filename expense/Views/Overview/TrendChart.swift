//  TrendChart.swift
//  expense

import SwiftUI
import Charts

// MARK: - Chart

private struct ChartPoint: Identifiable {
    let date: Date
    let value: Int
    var id: Date { date }
}

private enum TrendCompare: String, CaseIterable, Identifiable {
    case previous = "Last"
    case average = "Average"
    var id: Self { self }
}

struct TrendChart: View {
    let summary: PeriodSummary
    let previous: PeriodSummary
    let entries: [LedgerEntry]
    let flow: Flow

    @AppStorage("trendCompare") private var compareRaw = TrendCompare.previous.rawValue

    private var bucketName: String {
        summary.period.bucket == .hour ? "hour" : summary.period.bucket == .month ? "month" : "day"
    }

    var body: some View {
        let buckets = summary.buckets(for: flow)
        let current = buckets.filter { $0.start <= .now }.map { ChartPoint(date: $0.start, value: $0.totalMinor) }
        let prior = zip(buckets.map(\.start), previous.buckets(for: flow)).map { ChartPoint(date: $0, value: $1.totalMinor) }
        let stats = summary.averagePerBucket(in: entries, flow: flow)
        let canChoose = (stats?.periods ?? 0) > 2
        let mode: TrendCompare = canChoose ? (TrendCompare(rawValue: compareRaw) ?? .previous) : .previous
        let series = summary.averageSeries(in: entries, flow: flow)
        let averages = zip(buckets.map(\.start), series).map { ChartPoint(date: $0, value: $1) }
        let maxValue = max(current.map(\.value).max() ?? 0, mode == .previous ? (prior.map(\.value).max() ?? 0) : (series.max() ?? 0), 1)
        let calendar = Calendar.current
        let halfBucket = buckets.first.flatMap { first in
            calendar.date(byAdding: summary.period.bucket, value: 1, to: first.start).map { $0.timeIntervalSince(first.start) / 2 }
        } ?? 0

        VStack(spacing: Spacing.sm) {
            HStack {
                legend(Theme.brand, summary.period.isCurrent(summary.interval) ? "This \(summary.period.unitName)" : summary.period.label(for: summary.interval))
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Theme.ink)
                Spacer(minLength: Spacing.sm)
                if canChoose { compareControl(mode) }
            }
            TrendPlot(
                summary: summary,
                current: current,
                prior: prior,
                mode: mode,
                averages: averages,
                maxValue: maxValue,
                halfBucket: halfBucket,
                bucketName: bucketName
            )

            if mode == .average {
                legend(Theme.accent, "Average per \(bucketName)")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(Theme.muted)
            } else if !canChoose {
                legend(Theme.accent, "Previous \(summary.period.unitName)")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(Theme.muted)
            }
        }
        .padding(16)
        .background(Theme.surface, in: .rect(cornerRadius: Radius.xl, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: Radius.xl, style: .continuous).strokeBorder(Theme.tile, lineWidth: 1))
        .padding(.horizontal)
        .padding(.top, -8)
    }

    private func compareControl(_ mode: TrendCompare) -> some View {
        HStack(spacing: 0) {
            ForEach(TrendCompare.allCases) { item in
                let selected = mode == item
                Button {
                    withAnimation(.snappy(duration: 0.25)) { compareRaw = item.rawValue }
                } label: {
                    HStack(spacing: Spacing.xxs) {
                        Circle().fill(Theme.accent).frame(width: 6, height: 6)
                            .opacity(selected ? 1 : 0.4)
                        Text(item == .previous ? "Last" : "Avg")
                    }
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(selected ? Theme.ink : Theme.muted)
                    .padding(.horizontal, Spacing.sm)
                    .frame(minHeight: 32)
                    .background(selected ? Theme.fill : .clear, in: .capsule)
                    .frame(minHeight: TouchTarget.minimum)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(item == .previous ? "Last \(summary.period.unitName)" : "\(bucketName.capitalized) average")
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
    }

    private func legend(_ color: some ShapeStyle, _ text: String) -> some View {
        HStack(spacing: Spacing.xs) {
            Circle().fill(color).frame(width: 8, height: 8)
            Text(text)
        }
    }
}

private struct TrendPlot: View {
    let summary: PeriodSummary
    let current: [ChartPoint]
    let prior: [ChartPoint]
    let mode: TrendCompare
    let averages: [ChartPoint]
    let maxValue: Int
    let halfBucket: TimeInterval
    let bucketName: String

    @State private var rawSelection: Date?

    var body: some View {
        let shown = rawSelection.flatMap { date in current.min { abs($0.date.timeIntervalSince(date)) < abs($1.date.timeIntervalSince(date)) } }
            Chart {
                ForEach(current) { point in
                    BarMark(
                        x: .value("Date", point.date, unit: summary.period.bucket),
                        y: .value("Total", Money.double(point.value)),
                        width: .ratio(0.8)
                    )
                    .foregroundStyle(Theme.brand)
                    .clipShape(UnevenRoundedRectangle(topLeadingRadius: 6, topTrailingRadius: 6))
                }

                switch mode {
                case .previous:
                    ForEach(prior) { point in
                        LineMark(
                            x: .value("Date", point.date.addingTimeInterval(halfBucket)),
                            y: .value("Previous", Money.double(point.value))
                        )
                        .interpolationMethod(.monotone)
                        .foregroundStyle(Theme.accent)
                        .lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
                    }
                case .average:
                    ForEach(averages) { point in
                        LineMark(
                            x: .value("Date", point.date.addingTimeInterval(halfBucket)),
                            y: .value("Average", Money.double(point.value))
                        )
                        .interpolationMethod(.monotone)
                        .foregroundStyle(Theme.accent)
                        .lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round, dash: [6, 4]))
                    }
                }

                if let shown {
                    RuleMark(x: .value("Selected", shown.date, unit: summary.period.bucket))
                        .foregroundStyle(Theme.brand.opacity(0.7))
                        .lineStyle(StrokeStyle(lineWidth: 1.2))
                        .annotation(position: .top, spacing: Spacing.xs, overflowResolution: .init(x: .fit(to: .chart), y: .fit(to: .chart))) {
                            Tooltip(
                                point: shown,
                                previous: prior.first { $0.date == shown.date }?.value,
                                average: averages.first { $0.date == shown.date }?.value,
                                currency: summary.currency,
                                period: summary.period
                            )
                        }

                }
            }
            .chartYScale(domain: 0...(Money.double(maxValue) * 1.15))
            .chartYAxis {
                AxisMarks(position: .leading, values: .automatic(desiredCount: 4)) { value in
                    AxisValueLabel {
                        if let amount = value.as(Double.self) {
                            Text(amount, format: .number.notation(.compactName).precision(.significantDigits(1...3)))
                        }
                    }
                    .foregroundStyle(Theme.muted)
                    .font(.caption2)
                }
            }
            .chartXAxis {
                AxisMarks(values: .stride(by: summary.period.bucket, count: summary.period.axisStride)) {
                    AxisGridLine(stroke: StrokeStyle(lineWidth: 1, dash: [2, 5]))
                        .foregroundStyle(Theme.muted.opacity(0.35))
                    AxisValueLabel(format: summary.period.axisFormat)
                        .foregroundStyle(Theme.muted)
                        .font(.footnote)
                }
            }
            .chartXSelection(value: $rawSelection)
            .containerRelativeFrame(.vertical) { height, _ in min(max(height * 0.3, 190), 280) }
        .accessibilityChartDescriptor(TrendDescriptor(
            points: current,
            prior: mode == .previous ? prior : [],
            period: summary.period,
            currency: summary.currency,
            title: "Total per \(bucketName) for the \(summary.period.unitName)"
        ))
        .sensoryFeedback(.selection, trigger: shown?.date)
    }
}

private struct TrendDescriptor: AXChartDescriptorRepresentable {
    let points: [ChartPoint]
    let prior: [ChartPoint]
    let period: Period
    let currency: String
    let title: String

    private func label(_ date: Date) -> String {
        date.formatted(period == .day ? .dateTime.hour() : (period == .year ? .dateTime.month(.wide) : .dateTime.day().month(.abbreviated)))
    }

    func makeChartDescriptor() -> AXChartDescriptor {
        let peak = max(points.map(\.value).max() ?? 0, prior.map(\.value).max() ?? 0, 1)
        let x = AXCategoricalDataAxisDescriptor(title: "Date", categoryOrder: points.map { label($0.date) })
        let y = AXNumericDataAxisDescriptor(title: "Total", range: 0...Money.double(peak), gridlinePositions: []) {
            Money.format(Int(($0 * 1000).rounded()), currency: currency)
        }
        var series = [AXDataSeriesDescriptor(
            name: "This \(period.unitName)",
            isContinuous: false,
            dataPoints: points.map { AXDataPoint(x: label($0.date), y: Money.double($0.value)) }
        )]
        if !prior.isEmpty {
            series.append(AXDataSeriesDescriptor(
                name: "Previous \(period.unitName)",
                isContinuous: false,
                dataPoints: prior.map { AXDataPoint(x: label($0.date), y: Money.double($0.value)) }
            ))
        }
        return AXChartDescriptor(title: title, summary: nil, xAxis: x, yAxis: y, additionalAxes: [], series: series)
    }

    func updateChartDescriptor(_ descriptor: AXChartDescriptor) {}
}

private struct Tooltip: View {
    let point: ChartPoint
    let previous: Int?
    let average: Int?
    let currency: String
    let period: Period

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.xxs) {
            Text(point.date.formatted(period == .day ? .dateTime.hour() : (period == .year ? .dateTime.month(.abbreviated) : .dateTime.day().month(.abbreviated))))
                .font(.caption2)
                .opacity(0.75)
            Text(Money.format(point.value, currency: currency))
                .font(.caption.weight(.bold))
                .monospacedDigit()
            if let previous { row("Previous", previous) }
            if let average { row("Average", average) }
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 12)
        .padding(.vertical, Spacing.xs)
        .background(Theme.brandDeep, in: .rect(cornerRadius: Radius.sm, style: .continuous))
        .softShadow(radius: 10, y: 4)
    }

    private func row(_ label: String, _ value: Int) -> some View {
        HStack(spacing: 8) {
            Text(label).opacity(0.75)
            Spacer(minLength: 0)
            Text(Money.format(value, currency: currency)).monospacedDigit()
        }
        .font(.caption2)
    }
}

// MARK: - Cards
