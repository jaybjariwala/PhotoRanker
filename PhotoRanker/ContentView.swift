//
//  ContentView.swift
//  PhotoRanker
//
//  Created by Jay Jariwala on 24/12/25.
//

import SwiftUI
import PhotosUI
import Vision

// 1. Enhanced Data Model
struct ImageItem: Identifiable, Equatable {
    let id = UUID()
    let image: UIImage
    var score: Float = 0.0
    var rank: Int? = nil // To show #1, #2, #3
    
    static func == (lhs: ImageItem, rhs: ImageItem) -> Bool {
        lhs.id == rhs.id
    }
}

struct ContentView: View {
    
    @State private var selectedItems: [PhotosPickerItem] = []
    @State private var processedImages: [ImageItem] = []
    @State private var isAnalyzing = false
    @State private var analysisDuration: Double = 0.0
    let timer = Timer.publish(every: 0.1, on: .main, in: .common).autoconnect()

    var body: some View {
        NavigationStack {
            ZStack {
                Color(uiColor: .systemGroupedBackground).ignoresSafeArea()
                
                mainListView
                
                if isAnalyzing {
                    loadingOverlay
                }
            }
            .navigationTitle("Photo Ranker")
            .toolbar {
                // Top-right Reset Button
                ToolbarItem(placement: .navigationBarTrailing) {
                    if !processedImages.isEmpty {
                        Button("Reset", role: .destructive) {
                            resetAll()
                        }
                    }
                }
                
                // Bottom prominent Add Button
                ToolbarItem(placement: .bottomBar) {
                    addPhotosButton
                }
            }
            .onChange(of: selectedItems) { _, newValue in
                processImages(newValue)
            }
        }
    }

    // MARK: - UI Components
    
    @ViewBuilder
    private var mainListView: some View {
        if processedImages.isEmpty {
            ContentUnavailableView {
                Label("No Photos Selected", systemImage: "photo.on.rectangle.angled")
            } description: {
                Text("Select 10 photos. AI will rank the top 3 based on composition and quality.")
            }
        } else {
            ScrollView {
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 20) {
                    ForEach(processedImages) { item in
                        ImprovedImageCard(item: item)
                    }
                }
                .padding()
            }
        }
    }

    private var addPhotosButton: some View {
        PhotosPicker(
            selection: $selectedItems,
            maxSelectionCount: 10,
            matching: .images,
            label: {
                HStack {
                    Image(systemName: "plus.circle.fill")
                    Text(processedImages.isEmpty ? "Select 10 Photos" : "Change Selection")
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .padding(.horizontal, 12)
                .background(Color.blue)
                .foregroundColor(.white)
                .cornerRadius(12)
            }
        )
    }

    private var loadingOverlay: some View {
        VStack(spacing: 15) {
            ProgressView()
                .scaleEffect(1.5)
            
            VStack(spacing: 4) {
                Text("AI Analysis in progress...")
                    .font(.subheadline)
                    .fontWeight(.medium)
                
                // This displays the ticking time
                Text(String(format: "%.1f seconds", analysisDuration))
                    .font(.caption)
                    .monospacedDigit() // Prevents text jumping
                    .foregroundColor(.secondary)
            }
        }
        .padding(30)
        .background(.ultraThinMaterial)
        .cornerRadius(20)
        .shadow(radius: 10)
        // This updates the UI timer every 0.1 seconds
        .onReceive(timer) { _ in
            if isAnalyzing {
                analysisDuration += 0.1
            }
        }
        // Reset timer when analysis starts
        .onAppear {
            analysisDuration = 0.0
        }
    }

    // MARK: - Logic
    
    private func resetAll() {
        selectedItems = []
        processedImages = []
    }

    private func processImages(_ items: [PhotosPickerItem]) {
        guard !items.isEmpty else { return }
        isAnalyzing = true
        let startTime = Date() // Mark start time
        
        Task {
            let results = await withTaskGroup(of: ImageItem?.self) { group in
                for item in items {
                    group.addTask {
                        if let data = try? await item.loadTransferable(type: Data.self),
                           let uiImage = UIImage(data: data) {
                            let score = await analyzeScore(uiImage)
                            return ImageItem(image: uiImage, score: score)
                        }
                        return nil
                    }
                }
                
                var tempResults: [ImageItem] = []
                for await item in group {
                    if let item = item { tempResults.append(item) }
                }
                return tempResults
            }
            
            await MainActor.run {
                // Calculate total time taken
                self.analysisDuration = Date().timeIntervalSince(startTime)
                
                let sorted = results.sorted { $0.score > $1.score }
                self.processedImages = sorted.enumerated().map { (index, item) in
                    var updatedItem = item
                    if index < 3 { updatedItem.rank = index + 1 }
                    return updatedItem
                }
                self.isAnalyzing = false
            }
        }
    }

    private func analyzeScore(_ image: UIImage) async -> Float {
        guard let cgImage = image.cgImage else { return 0 }
        let request = VNCalculateImageAestheticsScoresRequest()
        let handler = VNImageRequestHandler(cgImage: cgImage)
        try? handler.perform([request])
        let observation = request.results?.first as? VNImageAestheticsScoresObservation
        return observation?.overallScore ?? 0
    }
    
}

// MARK: - Enhanced Image Card
struct ImprovedImageCard: View {
    
    let item: ImageItem

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ZStack(alignment: .topTrailing) {
                Image(uiImage: item.image)
                    .resizable()
                    .scaledToFill()
                    .frame(width: 170, height: 170)
                    .clipShape(RoundedRectangle(cornerRadius: 15))
                    .shadow(color: .black.opacity(0.1), radius: 5, x: 0, y: 5)
                
                // Rank Badge (1, 2, or 3)
                if let rank = item.rank {
                    Text("#\(rank)")
                        .font(.caption).bold()
                        .padding(8)
                        // Dynamic background based on rank
                        .background(rankColor(for: rank))
                        .foregroundColor(rank == 1 ? .black : .white)
                        .clipShape(Circle())
                        .offset(x: -8, y: 8)
                        .overlay(
                            Circle()
                                .stroke(Color.white, lineWidth: 2)
                                .offset(x: -8, y: 8)
                        )
                }
            }
            
            // Score Display
            HStack {
                Text("Quality Score")
                    .font(.caption)
                    .foregroundColor(.secondary)
                Spacer()
                Text("\(Int(item.score * 100))")
                    .font(.caption.bold())
                    .foregroundColor(item.rank != nil ? .blue : .primary)
                Text("/ 100")
                    .font(.caption2)
                    .foregroundColor(.secondary)
            }
            .padding(.horizontal, 4)
            
            // Mini Score Bar
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Color.gray.opacity(0.2))
                        .frame(height: 4)
                    Capsule()
                        .fill(item.rank != nil ? Color.blue : Color.gray)
                        .frame(width: geo.size.width * CGFloat(item.score), height: 4)
                }
            }
            .frame(height: 4)
            .padding(.horizontal, 4)
        }
    }
    
    private func rankColor(for rank: Int) -> Color {
        switch rank {
        case 1: return Color(red: 1.0, green: 0.84, blue: 0.0) // Gold
        case 2: return Color(red: 0.75, green: 0.75, blue: 0.75) // Silver
        case 3: return Color(red: 0.80, green: 0.50, blue: 0.20) // Bronze
        default: return Color.gray
        }
    }
    
}

#Preview {
    ContentView()
}
