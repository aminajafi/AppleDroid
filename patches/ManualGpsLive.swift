// SPDX-License-Identifier: GPL-2.0-or-later

import CoreLocation
import MapKit
import SwiftUI

enum ManualGpsMode: String, CaseIterable, Identifiable {
    case point = "Point"
    case route = "Route"
    case joystick = "Joystick"

    var id: String { rawValue }
}

@MainActor
@Observable
final class ManualGpsController {
    static let shared = ManualGpsController()

    var mode: ManualGpsMode = .point
    var currentCoordinate: CLLocationCoordinate2D?
    var waypoints: [CLLocationCoordinate2D] = []
    var speedKmh: Double = 25
    var loopRoute: Bool = true
    var isRouteRunning: Bool = false
    var joystickVector: CGSize = .zero

    private var routeSegmentIndex: Int = 0
    private var routeSegmentProgress: Double = 0
    private var timer: Timer?
    private var updateHandler: ((CLLocationCoordinate2D) -> Void)?

    private init() {}

    func bind(initialCoordinate: CLLocationCoordinate2D?, onUpdate: @escaping (CLLocationCoordinate2D) -> Void) {
        updateHandler = onUpdate
        if currentCoordinate == nil, let initialCoordinate {
            currentCoordinate = initialCoordinate
        }
    }

    func setSinglePoint(_ coordinate: CLLocationCoordinate2D) {
        guard CLLocationCoordinate2DIsValid(coordinate) else { return }
        stopRoute()
        currentCoordinate = coordinate
        updateHandler?(coordinate)
    }

    func addWaypoint(_ coordinate: CLLocationCoordinate2D) {
        guard CLLocationCoordinate2DIsValid(coordinate) else { return }
        waypoints.append(coordinate)
        if currentCoordinate == nil {
            currentCoordinate = coordinate
            updateHandler?(coordinate)
        }
    }

    func clearWaypoints() {
        stopRoute()
        waypoints.removeAll()
        routeSegmentIndex = 0
        routeSegmentProgress = 0
    }

    func startRoute() {
        guard waypoints.count >= 2 else { return }
        isRouteRunning = true
        if routeSegmentIndex >= waypoints.count - 1 {
            routeSegmentIndex = 0
            routeSegmentProgress = 0
        }
        currentCoordinate = waypoints[routeSegmentIndex]
        if let currentCoordinate {
            updateHandler?(currentCoordinate)
        }
        ensureTimer()
    }

    func stopRoute() {
        isRouteRunning = false
        if joystickVector == .zero {
            timer?.invalidate()
            timer = nil
        }
    }

    func setJoystickVector(_ vector: CGSize) {
        joystickVector = vector
        if vector == .zero {
            if !isRouteRunning {
                timer?.invalidate()
                timer = nil
            }
        } else {
            ensureTimer()
        }
    }

    func resetAll() {
        stopRoute()
        joystickVector = .zero
        timer?.invalidate()
        timer = nil
        waypoints.removeAll()
        currentCoordinate = nil
        routeSegmentIndex = 0
        routeSegmentProgress = 0
    }

    private func ensureTimer() {
        guard timer == nil else { return }
        timer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.tick(dt: 0.5)
            }
        }
    }

    private func tick(dt: Double) {
        if joystickVector != .zero {
            tickJoystick(dt: dt)
        } else if isRouteRunning {
            tickRoute(dt: dt)
        }
    }

    private func tickJoystick(dt: Double) {
        let base = currentCoordinate ?? CLLocationCoordinate2D(latitude: 35.6892, longitude: 51.3890)
        let speedMetersPerSec = (speedKmh * 1000.0) / 3600.0
        let dx = Double(joystickVector.width)
        let dy = Double(-joystickVector.height) // screen up = north (+latitude)
        let magnitude = min(hypot(dx, dy), 1.0)
        guard magnitude > 0.05 else { return }

        let distance = speedMetersPerSec * dt * magnitude
        let northMeters = distance * (dy / hypot(dx, dy))
        let eastMeters = distance * (dx / hypot(dx, dy))

        let dLat = northMeters / 111_320.0
        let cosLat = max(cos(base.latitude * .pi / 180.0), 0.01)
        let dLon = eastMeters / (111_320.0 * cosLat)

        let next = CLLocationCoordinate2D(
            latitude: min(max(base.latitude + dLat, -89.9), 89.9),
            longitude: normalizeLongitude(base.longitude + dLon)
        )
        currentCoordinate = next
        updateHandler?(next)
    }

    private func tickRoute(dt: Double) {
        guard waypoints.count >= 2 else {
            stopRoute()
            return
        }
        if routeSegmentIndex >= waypoints.count - 1 {
            if loopRoute {
                routeSegmentIndex = 0
                routeSegmentProgress = 0
            } else {
                stopRoute()
                return
            }
        }

        let start = waypoints[routeSegmentIndex]
        let end = waypoints[routeSegmentIndex + 1]
        let segmentMeters = CLLocation(latitude: start.latitude, longitude: start.longitude)
            .distance(from: CLLocation(latitude: end.latitude, longitude: end.longitude))

        let stepMeters = ((speedKmh * 1000.0) / 3600.0) * dt
        if segmentMeters < 0.5 {
            routeSegmentProgress = 1.0
        } else {
            routeSegmentProgress += stepMeters / segmentMeters
        }

        while routeSegmentProgress >= 1.0 {
            routeSegmentProgress -= 1.0
            routeSegmentIndex += 1
            if routeSegmentIndex >= waypoints.count - 1 {
                if loopRoute {
                    routeSegmentIndex = 0
                } else {
                    let finalCoord = waypoints[waypoints.count - 1]
                    currentCoordinate = finalCoord
                    updateHandler?(finalCoord)
                    stopRoute()
                    return
                }
            }
        }

        let a = waypoints[routeSegmentIndex]
        let b = waypoints[routeSegmentIndex + 1]
        let next = CLLocationCoordinate2D(
            latitude: a.latitude + (b.latitude - a.latitude) * routeSegmentProgress,
            longitude: a.longitude + (b.longitude - a.longitude) * routeSegmentProgress
        )
        currentCoordinate = next
        updateHandler?(next)
    }

    private func normalizeLongitude(_ lon: Double) -> Double {
        var value = lon
        while value > 180 { value -= 360 }
        while value < -180 { value += 360 }
        return value
    }
}

/// Interactive Manual GPS picker supporting single Point, multi-point Route simulation, and Live Joystick.
struct ManualGpsPickerView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var controller = ManualGpsController.shared
    @State private var cameraPosition: MapCameraPosition = .automatic
    @State private var query = ""
    @State private var results: [MKMapItem] = []
    @State private var searching = false
    @State private var searchMessage: String?

    let initialLatitude: Double?
    let initialLongitude: Double?
    let onSave: (CLLocationCoordinate2D) -> Void
    let onClear: () -> Void

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                HStack {
                    TextField("Search city, address or place", text: $query)
                        .textFieldStyle(.roundedBorder)
                        .submitLabel(.search)
                        .onSubmit { Task { await search() } }
                    Button("Search") { Task { await search() } }
                        .disabled(query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || searching)
                }
                .padding(.horizontal)
                .padding(.top, 10)
                .padding(.bottom, 8)

                Picker("GPS Mode", selection: $controller.mode) {
                    ForEach(ManualGpsMode.allCases) { mode in
                        Text(mode.rawValue).tag(mode)
                    }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal)
                .padding(.bottom, 8)

                if searching {
                    ProgressView().padding(.bottom, 8)
                }
                if let searchMessage {
                    Text(searchMessage).font(.footnote).foregroundStyle(.secondary).padding(.horizontal)
                }
                if !results.isEmpty {
                    ScrollView(.horizontal) {
                        HStack {
                            ForEach(Array(results.enumerated()), id: \.offset) { _, item in
                                Button(item.name ?? item.placemark.title ?? "Place") {
                                    jumpTo(item.placemark.coordinate)
                                    results = []
                                }
                                .buttonStyle(.bordered)
                            }
                        }
                        .padding(.horizontal)
                    }
                    .padding(.bottom, 8)
                }

                MapReader { proxy in
                    Map(position: $cameraPosition) {
                        if controller.waypoints.count >= 2 {
                            MapPolyline(coordinates: controller.waypoints)
                                .stroke(.green, lineWidth: 3)
                        }
                        ForEach(Array(controller.waypoints.enumerated()), id: \.offset) { index, coord in
                            Marker("P\(index + 1)", coordinate: coord)
                                .tint(.blue)
                        }
                        if let coord = controller.currentCoordinate {
                            Marker("Manual GPS", coordinate: coord)
                                .tint(.green)
                        }
                    }
                    .onTapGesture { point in
                        guard let coordinate = proxy.convert(point, from: .local) else { return }
                        switch controller.mode {
                        case .point, .joystick:
                            controller.setSinglePoint(coordinate)
                        case .route:
                            controller.addWaypoint(coordinate)
                        }
                    }
                    .overlay(alignment: .bottom) {
                        if let coord = controller.currentCoordinate {
                            Text(String(format: "%.6f, %.6f", coord.latitude, coord.longitude))
                                .font(.caption.monospaced())
                                .padding(9)
                                .background(.regularMaterial, in: Capsule())
                                .padding()
                        } else {
                            Text(controller.mode == .route ? "Tap map to add route waypoints" : "Tap the map to select a location")
                                .font(.footnote)
                                .padding(9)
                                .background(.regularMaterial, in: Capsule())
                                .padding()
                        }
                    }
                    .overlay(alignment: .bottomTrailing) {
                        if controller.mode == .joystick {
                            GpsJoystickPad { vector in
                                controller.setJoystickVector(vector)
                            }
                            .padding()
                        }
                    }
                }

                if controller.mode == .route || controller.mode == .joystick {
                    VStack(spacing: 8) {
                        HStack {
                            Text("Speed: \(Int(controller.speedKmh)) km/h")
                                .font(.caption.weight(.medium))
                                .frame(width: 105, alignment: .leading)
                            Slider(value: $controller.speedKmh, in: 5...120, step: 5)
                        }
                        if controller.mode == .route {
                            HStack(spacing: 10) {
                                Toggle("Loop", isOn: $controller.loopRoute)
                                    .labelsHidden()
                                Text("Loop").font(.caption)
                                Spacer()
                                Button("Clear Route") { controller.clearWaypoints() }
                                    .buttonStyle(.bordered)
                                    .disabled(controller.waypoints.isEmpty)
                                Button(controller.isRouteRunning ? "Stop Route" : "Start Route") {
                                    if controller.isRouteRunning {
                                        controller.stopRoute()
                                    } else {
                                        controller.startRoute()
                                    }
                                }
                                .buttonStyle(.borderedProminent)
                                .tint(controller.isRouteRunning ? .red : .green)
                                .disabled(controller.waypoints.count < 2)
                            }
                        }
                    }
                    .padding(.horizontal)
                    .padding(.vertical, 10)
                    .background(.bar)
                }
            }
            .navigationTitle("Manual & Live GPS")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } }
                ToolbarItem(placement: .topBarTrailing) {
                    if initialLatitude != nil && initialLongitude != nil || controller.currentCoordinate != nil {
                        Button("Clear") {
                            controller.resetAll()
                            onClear()
                            dismiss()
                        }
                    }
                }
            }
            .safeAreaInset(edge: .bottom) {
                if controller.mode == .point {
                    Button("Save location") {
                        guard let coord = controller.currentCoordinate else { return }
                        onSave(coord)
                        dismiss()
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(controller.currentCoordinate == nil)
                    .frame(maxWidth: .infinity)
                    .padding()
                    .background(.bar)
                }
            }
            .onAppear {
                let initial = initialLatitude.flatMap { lat in
                    initialLongitude.map { CLLocationCoordinate2D(latitude: lat, longitude: $0) }
                }
                controller.bind(initialCoordinate: initial, onUpdate: onSave)
                if let focus = controller.currentCoordinate ?? initial {
                    focusMap(focus)
                }
            }
        }
        .presentationDetents([.large])
    }

    private func jumpTo(_ coordinate: CLLocationCoordinate2D) {
        guard CLLocationCoordinate2DIsValid(coordinate) else { return }
        if controller.mode == .route {
            controller.addWaypoint(coordinate)
        } else {
            controller.setSinglePoint(coordinate)
        }
        focusMap(coordinate)
    }

    private func focusMap(_ coordinate: CLLocationCoordinate2D) {
        cameraPosition = .region(
            MKCoordinateRegion(
                center: coordinate, span: MKCoordinateSpan(latitudeDelta: 0.05, longitudeDelta: 0.05)))
    }

    @MainActor private func search() async {
        let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        searching = true
        searchMessage = nil
        defer { searching = false }
        do {
            let request = MKLocalSearch.Request()
            request.naturalLanguageQuery = text
            let response = try await MKLocalSearch(request: request).start()
            results = response.mapItems
            if results.isEmpty { searchMessage = "No matching places found" }
        } catch {
            searchMessage = error.localizedDescription
        }
    }
}

private struct GpsJoystickPad: View {
    let onVectorChanged: (CGSize) -> Void
    @State private var knobOffset: CGSize = .zero
    private let maxRadius: CGFloat = 34

    var body: some View {
        ZStack {
            Circle()
                .fill(.ultraThinMaterial)
                .frame(width: 96, height: 96)
                .overlay(Circle().strokeBorder(Color.primary.opacity(0.18), lineWidth: 1))
            Circle()
                .fill(Color.green.opacity(0.88))
                .frame(width: 38, height: 38)
                .offset(knobOffset)
                .shadow(radius: 3)
        }
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { value in
                    let dx = value.translation.width
                    let dy = value.translation.height
                    let dist = hypot(dx, dy)
                    let clamped = dist > maxRadius ? maxRadius / dist : 1.0
                    let offset = CGSize(width: dx * clamped, height: dy * clamped)
                    knobOffset = offset
                    onVectorChanged(CGSize(width: offset.width / maxRadius, height: offset.height / maxRadius))
                }
                .onEnded { _ in
                    withAnimation(.spring(response: 0.25)) {
                        knobOffset = .zero
                    }
                    onVectorChanged(.zero)
                }
        )
    }
}
