//
//  MPMTempoAuditSheet.swift
//  DancePlayer
//
//  Created for DancePlayer (Apple Multiplatform).
//  Detailed MPM Tempo Audit sheet:
//  - Displays prefilled vs calculated MPM values
//  - Shows differences and highlights tracks that require adjustment
//  - Lets the user review the audit and write MPM & TBPM tags to files with one click
//

import SwiftUI
import SwiftData

public struct MPMTempoAuditSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    let tracks: [Track]
    
    @State private var auditSummary: MPMBatchAuditSummary? = nil
    @State private var isApplying = false
    @State private var hasApplied = false
    @State private var appliedCount = 0
    @State private var filterOnlyDiscrepancies = true
    
    public init(tracks: [Track]) {
        self.tracks = tracks
    }
    
    private var displayedResults: [MPMTrackAuditResult] {
        guard let summary = auditSummary else { return [] }
        if filterOnlyDiscrepancies {
            return summary.results.filter { $0.hasDiscrepancy }
        }
        return summary.results
    }
    
    public var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                if let summary = auditSummary {
                    // Header Status Card
                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            VStack(alignment: .leading, spacing: 4) {
                                Text("MPM Tempo Audit & Sync")
                                    .font(.title2.bold())
                                    .foregroundColor(.white)
                                
                                Text("\(summary.totalScanned) song(s) scanned across library")
                                    .font(.subheadline)
                                    .foregroundColor(.secondary)
                            }
                            
                            Spacer()
                            
                            if !hasApplied {
                                Button(action: applyUpdates) {
                                    HStack(spacing: 8) {
                                        if isApplying {
                                            ProgressView()
                                                .controlSize(.small)
                                        } else {
                                            Image(systemName: "checkmark.seal.fill")
                                        }
                                        Text(isApplying ? "Writing MP3 Tags..." : "Write MPM to MP3 Tags")
                                    }
                                    .font(.headline.bold())
                                    .foregroundColor(.white)
                                    .padding(.horizontal, 16)
                                    .padding(.vertical, 10)
                                    .background(Color.green)
                                    .cornerRadius(10)
                                }
                                .buttonStyle(.plain)
                                .disabled(isApplying || summary.results.isEmpty)
                            } else {
                                Label("Tags Written Successfully", systemImage: "checkmark.circle.fill")
                                    .font(.headline.bold())
                                    .foregroundColor(.green)
                            }
                        }
                        
                        // Summary Metric Chips
                        HStack(spacing: 12) {
                            statBadge(
                                title: "Normalized (MPM in BPM Tag)",
                                count: summary.normalizedCount,
                                color: summary.normalizedCount > 0 ? .orange : .secondary
                            )
                            statBadge(
                                title: "Default Assigned (Missing)",
                                count: summary.defaultAssignedCount,
                                color: summary.defaultAssignedCount > 0 ? .yellow : .secondary
                            )
                            statBadge(
                                title: "Already Verified",
                                count: summary.alreadyCorrectCount,
                                color: .green
                            )
                        }
                        
                        Divider().background(Color.white.opacity(0.1))
                        
                        // Filter Toggle
                        HStack {
                            Toggle("Show only songs with tempo differences", isOn: $filterOnlyDiscrepancies)
                                .toggleStyle(.switch)
                                .font(.subheadline)
                                .foregroundColor(.white.opacity(0.9))
                            
                            Spacer()
                            
                            Text("Showing \(displayedResults.count) song(s)")
                                .font(.caption.monospacedDigit())
                                .foregroundColor(.secondary)
                        }
                    }
                    .padding(20)
                    .background(Color(white: 0.12))
                    
                    // Results List
                    if displayedResults.isEmpty {
                        VStack(spacing: 12) {
                            Spacer()
                            Image(systemName: "checkmark.circle")
                                .font(.system(size: 44))
                                .foregroundColor(.green)
                            Text("All Songs Have Consistent MPM Values")
                                .font(.headline)
                                .foregroundColor(.white)
                            Text("No tempo discrepancies detected across scanned tracks.")
                                .font(.subheadline)
                                .foregroundColor(.secondary)
                            Spacer()
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    } else {
                        List {
                            ForEach(displayedResults) { item in
                                auditRow(for: item)
                                    .listRowBackground(Color(white: 0.08))
                            }
                        }
                        .listStyle(.plain)
                    }
                } else {
                    VStack(spacing: 16) {
                        ProgressView()
                        Text("Analyzing song tempos and tag metadata...")
                            .foregroundColor(.secondary)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .background(Color(white: 0.06).ignoresSafeArea())
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") {
                        dismiss()
                    }
                }
            }
            .task {
                runAudit()
            }
        }
        #if os(macOS)
        .frame(minWidth: 720, minHeight: 520)
        #endif
    }
    
    private func statBadge(title: String, count: Int, color: Color) -> some View {
        HStack(spacing: 8) {
            Circle()
                .fill(color)
                .frame(width: 10, height: 10)
            
            Text("\(count)")
                .font(.headline.monospacedDigit().bold())
                .foregroundColor(.white)
            
            Text(title)
                .font(.caption)
                .foregroundColor(.secondary)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(Color.white.opacity(0.06))
        .cornerRadius(8)
    }
    
    private func auditRow(for item: MPMTrackAuditResult) -> some View {
        HStack(spacing: 16) {
            // Dance Tag
            Text(item.danceType.abbreviation)
                .font(.caption.bold())
                .foregroundColor(.white)
                .frame(width: 32, height: 26)
                .background(item.danceType.accentColor)
                .cornerRadius(6)
            
            // Track Info
            VStack(alignment: .leading, spacing: 3) {
                Text(item.title)
                    .font(.body.bold())
                    .foregroundColor(.white)
                    .lineLimit(1)
                
                HStack(spacing: 6) {
                    if !item.artist.isEmpty {
                        Text(item.artist)
                            .font(.caption)
                            .foregroundColor(.secondary)
                            .lineLimit(1)
                        Text("•").foregroundColor(.secondary)
                    }
                    Text(item.danceType.rawValue)
                        .font(.caption)
                        .foregroundColor(.secondary)
                    Text("•").foregroundColor(.secondary)
                    Text("\(item.danceType.beatsPerBar) beats/bar")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                
                Text(item.statusDescription)
                    .font(.caption2)
                    .foregroundColor(item.hasDiscrepancy ? .orange : .green)
                    .padding(.top, 2)
            }
            
            Spacer()
            
            // Comparison: Original vs Corrected MPM
            HStack(spacing: 12) {
                VStack(alignment: .trailing, spacing: 2) {
                    Text("Current Tag")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                    Text(item.originalMPMFormatted)
                        .font(.subheadline.monospacedDigit())
                        .foregroundColor(item.hasDiscrepancy ? .red.opacity(0.8) : .secondary)
                }
                
                if item.hasDiscrepancy {
                    Image(systemName: "arrow.right")
                        .font(.caption.bold())
                        .foregroundColor(.orange)
                    
                    VStack(alignment: .trailing, spacing: 2) {
                        Text("New MPM")
                            .font(.caption2)
                            .foregroundColor(.secondary)
                        Text(item.correctedMPMFormatted)
                            .font(.headline.monospacedDigit().bold())
                            .foregroundColor(.green)
                    }
                }
            }
        }
        .padding(.vertical, 6)
    }
    
    private func runAudit() {
        let summary = MPMTempoAuditService.shared.analyzeTracks(tracks)
        self.auditSummary = summary
    }
    
    private func applyUpdates() {
        guard let summary = auditSummary else { return }
        isApplying = true
        
        Task {
            let count = await MPMTempoAuditService.shared.applyAuditUpdates(
                tracks: tracks,
                auditResults: summary.results
            )
            try? modelContext.save()
            
            await MainActor.run {
                self.appliedCount = count
                self.isApplying = false
                self.hasApplied = true
                runAudit() // re-run to verify zero remaining discrepancies
            }
        }
    }
}
