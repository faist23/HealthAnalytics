//
//  ACWRTrendCard.swift (FIXED)
//  HealthAnalytics
//
//  Compatible with existing PredictiveReadinessService
//

import SwiftUI
import Charts

// Simple model for ACWR data points
struct ACWRDataPoint: Identifiable {
    let id = UUID()
    let date: Date
    let value: Double
}

extension Array where Element == ACWRDataPoint {
    static var steadyCaption: String { "Very steady: your load ratio has barely moved this past week." }

    /// The ratio moved by 0.05 or less across the series. Adds a caption; never hides the chart.
    var isSteady: Bool {
        let values = map(\.value)
        guard let min = values.min(), let max = values.max() else { return false }
        return (max - min) <= 0.05
    }
}

struct ACWRTrendCard: View {
    let trend: [ACWRDataPoint]
    let currentAssessment: PredictiveReadinessService.ReadinessAssessment
    let primaryActivity: String
    
    @State private var showInfoSheet = false
    
    private var interpretation: String {
        // Phase 2.4 voice rule: Load is a descriptive dashboard. These captions
        // state what the load ratio means — action advice lives on the Coach tab.
        let latest = currentAssessment.acwr
        if latest < 0.8 {
            return "You've been doing less \(primaryActivity.lowercased()) than your body is used to. You're fresh, with headroom to build."
        } else if latest <= 1.3 {
            return "You're in the sweet spot for building fitness. Your training load is sustainable."
        } else if latest <= 1.5 {
            return "You've been doing more than usual lately. In this zone, fatigue starts to outpace adaptation."
        } else {
            return "You've done far more in the last week than your body is conditioned for — the zone where overtraining and injury risk climb sharply."
        }
    }
    
    private var stateLabel: String {
        switch currentAssessment.trend {
        case .overreaching: return "Overreaching"
        case .building: return "Building"
        case .optimal: return "Optimal"
        case .detraining: return "Detraining"
        }
    }

    private var stateColor: Color {
        switch currentAssessment.trend {
        case .overreaching: return .red
        case .building: return .orange
        case .optimal: return .green
        case .detraining: return .blue
        }
    }
    
    var body: some View {
        VStack(alignment: .leading, spacing: .spacingMd) {
            // Header with info button
            HStack {
                VStack(alignment: .leading, spacing: .spacingXs) {
                    Text("TRAINING LOAD BALANCE")
                        .font(.caption)
                        .fontWeight(.bold)
                        .foregroundStyle(.secondary)
                    
                    HStack(spacing: .spacingSm) {
                        Text(stateLabel)
                            .font(.title3)
                            .fontWeight(.bold)
                            .foregroundStyle(stateColor)
                        
                        Button {
                            showInfoSheet = true
                        } label: {
                            Image(systemName: "info.circle")
                                .font(.caption)
                                .foregroundStyle(Color.accent)
                        }
                    }
                }

                Spacer()

                // Current ratio - big and prominent
                VStack(alignment: .trailing, spacing: 2) {
                    Text(String(format: "%.2f", currentAssessment.acwr))
                        .font(.system(size: 32, weight: .black, design: .monospaced))
                        .foregroundStyle(stateColor)
                    Text("ratio")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
            
            // Interpretation
            Text(interpretation)
                .font(.subheadline)
                .foregroundStyle(.primary)
                .padding(.vertical, .spacingSm)
            
            // With no load in 28 days the ratio defaults to 1.0, so there is no trend to draw.
            if !trend.isEmpty && currentAssessment.chronicLoad > 0 {
                // The LineMark/PointMark use unit: .day, which plots each data
                // point at the centre of its day-bucket. The rectangle's xStart /
                // xEnd are raw timestamps. trend.last.date is startOfDay(today),
                // so the rectangle would end at midnight Sunday morning while
                // Sunday's dot displays at mid-Sunday — 12 hours short visually.
                // Extending xEnd by one day makes the band span the full
                // Sunday bucket so the line and the band terminate together.
                let bandStart = trend.first?.date ?? Date()
                let bandEnd = (trend.last?.date ?? Date()).addingTimeInterval(86400)
                Chart {
                    // Sweet spot zone (0.8 - 1.3)
                    RectangleMark(
                        xStart: .value("Start", bandStart),
                        xEnd: .value("End", bandEnd),
                        yStart: .value("Low", 0.8),
                        yEnd: .value("High", 1.3)
                    )
                    .foregroundStyle(.green.opacity(0.15))
                    .annotation(position: .overlay, alignment: .topTrailing) {
                        Text("Sweet Spot")
                            .font(.caption2)
                            .foregroundStyle(.green.opacity(0.6))
                            .padding(.trailing, 4)
                            .padding(.top, 4)
                    }
                    
                    // Baseline at 1.0
                    RuleMark(y: .value("Baseline", 1.0))
                        .lineStyle(StrokeStyle(lineWidth: 1, dash: [5]))
                        .foregroundStyle(.gray.opacity(0.5))
                    
                    // Actual trend line. .monotone preserves monotonicity through
                    // control points and never overshoots at the endpoints —
                    // catmullRom synthesises phantom controls by reflection,
                    // which pulled the leading tail below the y-domain when the
                    // Mon→Tue tangent was steep (and the trailing tail above
                    // on sharp Sat→Sun ramps).
                    ForEach(trend) { day in
                        LineMark(
                            x: .value("Date", day.date, unit: .day),
                            y: .value("Ratio", day.value)
                        )
                        .interpolationMethod(.monotone)
                        .foregroundStyle(stateColor)
                        .lineStyle(StrokeStyle(lineWidth: 3))
                        
                        PointMark(
                            x: .value("Date", day.date, unit: .day),
                            y: .value("Ratio", day.value)
                        )
                        .foregroundStyle(stateColor)
                    }
                }
                .frame(height: 140)
                .chartYScale(domain: 0.5...2.0)
                .chartXAxis {
                    AxisMarks(values: .stride(by: .day)) { _ in
                        AxisGridLine()
                        AxisValueLabel(format: .dateTime.weekday(.abbreviated))
                            .font(.caption2)
                    }
                }
                .chartYAxis {
                    AxisMarks(position: .leading) { value in
                        AxisValueLabel {
                            if let v = value.as(Double.self) {
                                Text(String(format: "%.1f", v))
                                    .font(.caption2)
                            }
                        }
                        AxisGridLine()
                    }
                }

                if trend.isSteady {
                    Text([ACWRDataPoint].steadyCaption)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            
            // What this means section
            VStack(alignment: .leading, spacing: .spacingSm) {
                Text("What This Means")
                    .font(.caption)
                    .fontWeight(.semibold)
                    .textCase(.uppercase)
                    .foregroundStyle(.secondary)
                
                HStack(spacing: .spacingMd) {
                    VStack(alignment: .leading, spacing: .spacingXs) {
                        Text("Acute Load")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                        Text(String(format: "%.0f", currentAssessment.acuteLoad))
                            .font(.callout)
                            .fontWeight(.semibold)
                        Text("last 7 days")
                            .font(.caption2)
                            .foregroundStyle(.secondary.opacity(0.7))
                    }
                    
                    Image(systemName: "arrow.right")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    
                    VStack(alignment: .leading, spacing: .spacingXs) {
                        Text("Chronic Load")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                        Text(String(format: "%.0f", currentAssessment.chronicLoad))
                            .font(.callout)
                            .fontWeight(.semibold)
                        Text("last 28 days")
                            .font(.caption2)
                            .foregroundStyle(.secondary.opacity(0.7))
                    }
                }
            }
            .padding(.top, .spacingSm)
        }
        .padding()
        .sheet(isPresented: $showInfoSheet) {
            ACWRExplainerSheet()
        }
    }
}

// Rename to avoid conflict with existing ACWRInfoSheet
struct ACWRExplainerSheet: View {
    @Environment(\.dismiss) var dismiss
    
    var body: some View {
        NavigationView {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    
                    Group {
                        Text("Understanding Your Training Load")
                            .font(.title2)
                            .fontWeight(.bold)
                        
                        Text("The Acute:Chronic Workload Ratio (ACWR) helps you train hard while staying healthy.")
                            .foregroundStyle(.secondary)
                    }
                    
                    Divider()
                    
                    Group {
                        Text("How It Works")
                            .font(.headline)
                        
                        Text("We compare your recent training (last 7 days) to your normal training (last 28 days):")
                            .foregroundStyle(.secondary)
                        
                        VStack(alignment: .leading, spacing: 12) {
                            bulletPoint(
                                icon: "7.circle.fill",
                                color: .blue,
                                title: "Acute Load",
                                description: "Your training from the past week"
                            )
                            
                            bulletPoint(
                                icon: "28.circle.fill",
                                color: .green,
                                title: "Chronic Load",
                                description: "Your average training over the past month"
                            )
                            
                            bulletPoint(
                                icon: "divide.circle.fill",
                                color: .purple,
                                title: "The Ratio",
                                description: "Acute ÷ Chronic = How much harder you're training than normal"
                            )
                        }
                    }
                    
                    Divider()
                    
                    Group {
                        Text("What The Numbers Mean")
                            .font(.headline)
                        
                        VStack(alignment: .leading, spacing: 12) {
                            rangeCard(
                                range: "< 0.8",
                                label: "Fresh",
                                color: .blue,
                                description: "You're training less than usual. Good time to push harder or you risk losing fitness."
                            )
                            
                            rangeCard(
                                range: "0.8 - 1.3",
                                label: "Sweet Spot",
                                color: .green,
                                description: "Perfect balance. You're building fitness safely without overloading your body."
                            )
                            
                            rangeCard(
                                range: "1.3 - 1.5",
                                label: "Overreaching",
                                color: .orange,
                                description: "Training load is high. Monitor how you feel and be ready to dial it back if needed."
                            )
                            
                            rangeCard(
                                range: "> 1.5",
                                label: "Danger Zone",
                                color: .red,
                                description: "High injury risk. You're training significantly harder than your body is prepared for."
                            )
                        }
                    }
                    
                    Divider()
                    
                    Group {
                        Text("Example")
                            .font(.headline)
                        
                        Text("If your ACWR is 1.4:")
                            .font(.subheadline)
                            .fontWeight(.medium)
                        
                        Text("You're training 40% harder than your recent average. This might be intentional (race week, training camp), but if it's not planned, consider adding recovery.")
                            .foregroundStyle(.secondary)
                            .padding()
                            .background(Color(.systemGray6))
                            .cornerRadius(.radiusSm)
                    }
                }
                .padding()
            }
            .navigationTitle("Training Load Guide")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        dismiss()
                    }
                }
            }
        }
    }
    
    private func bulletPoint(icon: String, color: Color, title: String, description: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon)
                .font(.title3)
                .foregroundStyle(color)
                .frame(width: 24)
            
            VStack(alignment: .leading, spacing: .spacingXs) {
                Text(title)
                    .font(.subheadline)
                    .fontWeight(.semibold)
                Text(description)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }
    
    private func rangeCard(range: String, label: String, color: Color, description: String) -> some View {
        HStack(spacing: 12) {
            Text(range)
                .font(.system(.callout, design: .monospaced))
                .fontWeight(.bold)
                .foregroundStyle(color)
                .frame(width: 60, alignment: .leading)
            
            VStack(alignment: .leading, spacing: .spacingXs) {
                Text(label)
                    .font(.subheadline)
                    .fontWeight(.semibold)
                Text(description)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, .spacingSm)
    }
}

#Preview {
    ACWRTrendCard(
        trend: [
            ACWRDataPoint(date: Date().addingTimeInterval(-6*86400), value: 1.1),
            ACWRDataPoint(date: Date().addingTimeInterval(-5*86400), value: 1.15),
            ACWRDataPoint(date: Date().addingTimeInterval(-4*86400), value: 1.2),
            ACWRDataPoint(date: Date().addingTimeInterval(-3*86400), value: 1.25),
            ACWRDataPoint(date: Date().addingTimeInterval(-2*86400), value: 1.1),
            ACWRDataPoint(date: Date().addingTimeInterval(-1*86400), value: 1.0),
            ACWRDataPoint(date: Date(), value: 0.95)
        ],
        currentAssessment: .init(
            acwr: 0.95,
            chronicLoad: 100,
            acuteLoad: 95,
            trend: .optimal
        ),
        primaryActivity: "Ride"
    )
    .cardStyle(for: .recovery)
    .padding()
}

#Preview("Steady week") {
    ACWRTrendCard(
        trend: [1.005, 1.014, 1.013, 1.018, 1.017, 1.021, 1.017].enumerated().map { index, value in
            ACWRDataPoint(date: Date().addingTimeInterval(Double(index - 6) * 86400), value: value)
        },
        currentAssessment: .init(acwr: 1.017, chronicLoad: 38.8, acuteLoad: 39.5, trend: .optimal),
        primaryActivity: "Ride"
    )
    .cardStyle(for: .recovery)
    .padding()
}
