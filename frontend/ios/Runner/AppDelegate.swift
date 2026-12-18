import Contacts
import CoreLocation
import Flutter
import MapKit
import PDFKit
import UIKit
import UniformTypeIdentifiers
import Vision

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate, UIDocumentPickerDelegate, CLLocationManagerDelegate {
  private var pendingResult: FlutterResult?
  private var pendingLocationResult: FlutterResult?
  private var locationManager: CLLocationManager?
  private var anchorGeocodeCache: [String: CachedAnchorGeocode] = [:]
  private var cachedGpsCountry: (coordinate: CLLocationCoordinate2D, isoCountryCode: String)?

  private struct CachedAnchorGeocode {
    let coordinate: CLLocationCoordinate2D
    let isCountryOnly: Bool
    let isoCountryCode: String?
  }

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)

    let channel = FlutterMethodChannel(
      name: "sta/document_picker",
      binaryMessenger: engineBridge.applicationRegistrar.messenger()
    )
    channel.setMethodCallHandler { [weak self] call, result in
      switch call.method {
      case "pickDocument":
        self?.presentDocumentPicker(types: [.pdf, .image], result: result)
      case "pickJsonOrSta":
        self?.presentDocumentPicker(types: [.json, .plainText, .data], result: result)
      case "previewPdf":
        guard let args = call.arguments as? [String: Any],
              let typedData = args["bytes"] as? FlutterStandardTypedData else {
          result(false)
          return
        }
        let name = (args["name"] as? String) ?? "documento.pdf"
        self?.presentPdfPreview(data: typedData.data, name: name, result: result)
      default:
        result(FlutterMethodNotImplemented)
      }
    }

    let ocrChannel = FlutterMethodChannel(
      name: "sta/ocr_local",
      binaryMessenger: engineBridge.applicationRegistrar.messenger()
    )
    ocrChannel.setMethodCallHandler { [weak self] call, result in
      guard let args = call.arguments as? [String: Any],
            let typedData = args["bytes"] as? FlutterStandardTypedData else {
        result(nil)
        return
      }
      let data = typedData.data
      switch call.method {
      case "recognizeText":
        self?.runVisionOcr(data: data) { text in
          result(text)
        }
      case "prepareForIa":
        let maxSide = CGFloat((args["maxSide"] as? NSNumber)?.doubleValue ?? 768.0)
        let runOcr = (args["runOcr"] as? Bool) ?? true
        DispatchQueue.global(qos: .userInitiated).async {
          let resizedData = self?.resizeToJpeg(data: data, maxSide: maxSide) ?? data
          let ocrText = runOcr ? self?.performVisionOcrSync(data: data) : nil
          DispatchQueue.main.async {
            var payload: [String: Any] = [
              "bytes": FlutterStandardTypedData(bytes: resizedData),
              "mimeType": "image/jpeg",
            ]
            if let ocrText, !ocrText.isEmpty {
              payload["ocrText"] = ocrText
            }
            result(payload)
          }
        }
      default:
        result(FlutterMethodNotImplemented)
      }
    }

    let geocoderChannel = FlutterMethodChannel(
      name: "sta/geocoder",
      binaryMessenger: engineBridge.applicationRegistrar.messenger()
    )
    geocoderChannel.setMethodCallHandler { [weak self] call, result in
      switch call.method {
      case "geocode":
        guard let args = call.arguments as? [String: Any],
              let address = args["address"] as? String,
              !address.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
          result(nil)
          return
        }
        CLGeocoder().geocodeAddressString(address) { placemarks, _ in
          guard let loc = placemarks?.first?.location else {
            result(nil)
            return
          }
          result([
            "latitude": loc.coordinate.latitude,
            "longitude": loc.coordinate.longitude,
          ])
        }
      case "searchPlace":
        guard let args = call.arguments as? [String: Any],
              let query = args["query"] as? String,
              !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
          result(nil)
          return
        }
        let expectedName = (args["name"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
        let expectedCountryIso = (args["expectedCountryIso"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        let anchorQuery = (args["anchorQuery"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
        let anchorLat = (args["anchorLat"] as? NSNumber)?.doubleValue
        let anchorLng = (args["anchorLng"] as? NSNumber)?.doubleValue
        let category = (args["category"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
        let hasBranchHint = (args["hasBranchHint"] as? Bool) ?? true
        let isChain = (args["isChain"] as? Bool) ?? true
        self?.searchPlaceWithMapKit(
          query: query,
          expectedName: expectedName,
          expectedCountryIso: expectedCountryIso,
          anchorQuery: anchorQuery,
          anchorLat: anchorLat,
          anchorLng: anchorLng,
          category: category,
          hasBranchHint: hasBranchHint,
          isChain: isChain,
          result: result
        )
      default:
        result(FlutterMethodNotImplemented)
      }
    }

    let locationChannel = FlutterMethodChannel(
      name: "sta/location_country",
      binaryMessenger: engineBridge.applicationRegistrar.messenger()
    )
    locationChannel.setMethodCallHandler { [weak self] call, result in
      guard call.method == "getCountry" else {
        result(FlutterMethodNotImplemented)
        return
      }
      self?.requestCurrentCountry(result: result)
    }

    _ = ensureLocationManagerIfAuthorized()
  }

  private func presentPdfPreview(data: Data, name: String, result: @escaping FlutterResult) {
    let safeName = name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "documento.pdf" : name
    let tempUrl = FileManager.default.temporaryDirectory.appendingPathComponent(safeName)
    do {
      try data.write(to: tempUrl, options: .atomic)
    } catch {
      result(false)
      return
    }
    guard let doc = PDFDocument(url: tempUrl),
          let rootVC = UIApplication.shared.connectedScenes
            .compactMap({ $0 as? UIWindowScene })
            .flatMap({ $0.windows })
            .first(where: { $0.isKeyWindow })?.rootViewController else {
      result(false)
      return
    }
    let viewer = StaPdfViewerController(document: doc, fileUrl: tempUrl, title: safeName)
    let nav = UINavigationController(rootViewController: viewer)
    nav.modalPresentationStyle = .pageSheet
    rootVC.present(nav, animated: true)
    result(true)
  }

  private func requestCurrentCountry(result: @escaping FlutterResult) {
    if pendingLocationResult != nil {
      result(nil)
      return
    }
    let manager = locationManager ?? CLLocationManager()
    manager.delegate = self
    manager.desiredAccuracy = kCLLocationAccuracyKilometer
    locationManager = manager

    let status = manager.authorizationStatus
    if status == .denied || status == .restricted {
      result(nil)
      return
    }
    pendingLocationResult = result
    if status == .notDetermined {
      manager.requestWhenInUseAuthorization()
    } else if let cached = manager.location {
      reverseGeocodeCountry(location: cached)
    } else {
      manager.requestLocation()
    }
  }

  func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
    guard pendingLocationResult != nil else { return }
    let status = manager.authorizationStatus
    if status == .authorizedWhenInUse || status == .authorizedAlways {
      if let cached = manager.location {
        reverseGeocodeCountry(location: cached)
      } else {
        manager.requestLocation()
      }
    } else if status == .denied || status == .restricted {
      let res = pendingLocationResult
      pendingLocationResult = nil
      res?(nil)
    }
  }

  func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
    guard pendingLocationResult != nil else { return }
    guard let loc = locations.first else {
      let res = pendingLocationResult
      pendingLocationResult = nil
      res?(nil)
      return
    }
    reverseGeocodeCountry(location: loc)
  }

  func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
    guard pendingLocationResult != nil else { return }
    let res = pendingLocationResult
    pendingLocationResult = nil
    res?(nil)
  }

  private func reverseGeocodeCountry(location: CLLocation) {
    CLGeocoder().reverseGeocodeLocation(location) { [weak self] placemarks, _ in
      let res = self?.pendingLocationResult
      self?.pendingLocationResult = nil
      guard let place = placemarks?.first else {
        res?(nil)
        return
      }
      var payload: [String: String] = [:]
      if let country = place.country { payload["country"] = country }
      if let iso = place.isoCountryCode { payload["isoCountryCode"] = iso }
      res?(payload.isEmpty ? nil : payload)
    }
  }

  private func ensureLocationManagerIfAuthorized() -> CLLocationManager? {
    let manager = locationManager ?? CLLocationManager()
    let status = manager.authorizationStatus
    guard status == .authorizedWhenInUse || status == .authorizedAlways else {
      return nil
    }
    if locationManager == nil {
      manager.delegate = self
      manager.desiredAccuracy = kCLLocationAccuracyKilometer
      locationManager = manager
    }
    if manager.location == nil {
      manager.requestLocation()
    }
    return manager
  }

  private func searchPlaceWithMapKit(
    query: String,
    expectedName: String?,
    expectedCountryIso: String?,
    anchorQuery: String?,
    anchorLat: Double?,
    anchorLng: Double?,
    category: String?,
    hasBranchHint: Bool,
    isChain: Bool = true,
    result: @escaping FlutterResult
  ) {
    resolveAnchor(anchorQuery: anchorQuery, anchorLat: anchorLat, anchorLng: anchorLng) { [weak self] resolved in
      guard let self else {
        result(nil)
        return
      }
      self.applyGpsIfNearby(baseAnchor: resolved, expectedCountryIso: expectedCountryIso) { effectiveAnchor in
        let region = self.buildSearchRegion(anchor: effectiveAnchor)
        let anchorInput = MapKitAnchorInput(
          latitude: effectiveAnchor?.latitude,
          longitude: effectiveAnchor?.longitude,
          expectedCountryIso: expectedCountryIso,
          expectedCategory: category,
          hasBranchHint: hasBranchHint,
          isChain: isChain
        )

        self.executeLayeredMapKitSearch(
          query: query,
          region: region,
          expectedName: expectedName,
          anchor: anchorInput
        ) { items, evaluation in
          guard !items.isEmpty else {
            result(nil)
            return
          }
          result(self.buildMapKitPayload(items: items, evaluation: evaluation))
        }
      }
    }
  }

  private func resolveAnchor(
    anchorQuery: String?,
    anchorLat: Double?,
    anchorLng: Double?,
    completion: @escaping (CachedAnchorGeocode?) -> Void
  ) {
    if let lat = anchorLat, let lng = anchorLng, (lat != 0 || lng != 0) {
      completion(CachedAnchorGeocode(
        coordinate: CLLocationCoordinate2D(latitude: lat, longitude: lng),
        isCountryOnly: false,
        isoCountryCode: nil
      ))
      return
    }
    guard let raw = anchorQuery?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else {
      completion(nil)
      return
    }
    let cacheKey = raw.lowercased()
    if let cached = anchorGeocodeCache[cacheKey] {
      completion(cached)
      return
    }
    CLGeocoder().geocodeAddressString(raw) { [weak self] placemarks, _ in
      guard let place = placemarks?.first, let coord = place.location?.coordinate else {
        completion(nil)
        return
      }
      let hasSubCountryArea =
        !(place.locality?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true) ||
        !(place.subLocality?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true) ||
        !(place.administrativeArea?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true) ||
        !(place.thoroughfare?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true)
      let resolved = CachedAnchorGeocode(
        coordinate: coord,
        isCountryOnly: !hasSubCountryArea,
        isoCountryCode: place.isoCountryCode?.uppercased()
      )
      self?.anchorGeocodeCache[cacheKey] = resolved
      completion(resolved)
    }
  }

  private func applyGpsIfNearby(
    baseAnchor: CachedAnchorGeocode?,
    expectedCountryIso: String?,
    completion: @escaping (CLLocationCoordinate2D?) -> Void
  ) {
    guard let baseAnchor else {
      completion(nil)
      return
    }
    guard let manager = ensureLocationManagerIfAuthorized(), let gpsLoc = manager.location else {
      completion(baseAnchor.coordinate)
      return
    }
    let anchorLoc = CLLocation(latitude: baseAnchor.coordinate.latitude, longitude: baseAnchor.coordinate.longitude)
    let distanceKm = gpsLoc.distance(from: anchorLoc) / 1000.0

    if !baseAnchor.isCountryOnly {
      let useGps = MapKitPlaceScorer.shouldUseGpsForAnchor(
        gpsIso: nil,
        anchorIso: baseAnchor.isoCountryCode ?? expectedCountryIso,
        isCountryOnlyAnchor: false,
        distanceKm: distanceKm
      )
      completion(useGps ? gpsLoc.coordinate : baseAnchor.coordinate)
      return
    }

    let targetIso = (baseAnchor.isoCountryCode ?? expectedCountryIso)?.uppercased()
    resolveGpsCountryIso(location: gpsLoc) { gpsIso in
      let useGps = MapKitPlaceScorer.shouldUseGpsForAnchor(
        gpsIso: gpsIso,
        anchorIso: targetIso,
        isCountryOnlyAnchor: true,
        distanceKm: distanceKm
      )
      completion(useGps ? gpsLoc.coordinate : baseAnchor.coordinate)
    }
  }

  private func resolveGpsCountryIso(location: CLLocation, completion: @escaping (String?) -> Void) {
    if let cached = cachedGpsCountry {
      let cachedLoc = CLLocation(latitude: cached.coordinate.latitude, longitude: cached.coordinate.longitude)
      if location.distance(from: cachedLoc) < 5_000 {
        completion(cached.isoCountryCode)
        return
      }
    }
    CLGeocoder().reverseGeocodeLocation(location) { [weak self] placemarks, _ in
      guard let iso = placemarks?.first?.isoCountryCode?.trimmingCharacters(in: .whitespacesAndNewlines).uppercased(),
            !iso.isEmpty else {
        completion(nil)
        return
      }
      self?.cachedGpsCountry = (coordinate: location.coordinate, isoCountryCode: iso)
      completion(iso)
    }
  }

  private func buildSearchRegion(anchor: CLLocationCoordinate2D?) -> MKCoordinateRegion? {
    guard let anchor else { return nil }
    return MKCoordinateRegion(center: anchor, latitudinalMeters: 30_000, longitudinalMeters: 30_000)
  }

  private func executeLayeredMapKitSearch(
    query: String,
    region: MKCoordinateRegion?,
    expectedName: String?,
    anchor: MapKitAnchorInput,
    completion: @escaping ([MKMapItem], MapKitEvaluationResult) -> Void
  ) {
    let poiRequest = MKLocalSearch.Request()
    poiRequest.naturalLanguageQuery = query
    poiRequest.resultTypes = .pointOfInterest
    if let region {
      poiRequest.region = region
    }

    MKLocalSearch(request: poiRequest).start { [weak self] response, _ in
      guard let self else {
        completion([], MapKitEvaluationResult(best: nil, candidates: [], confident: false, discardReason: "erro_interno"))
        return
      }
      let poiItems = response?.mapItems ?? []
      let poiInputs = self.makeCandidateInputs(from: poiItems)
      let poiEval = MapKitPlaceScorer.evaluate(
        candidates: poiInputs,
        expectedName: expectedName,
        anchor: anchor
      )
      if poiEval.confident && poiEval.best != nil {
        completion(poiItems, poiEval)
        return
      }

      let generalRequest = MKLocalSearch.Request()
      generalRequest.naturalLanguageQuery = query
      if let region {
        generalRequest.region = region
      }
      MKLocalSearch(request: generalRequest).start { [weak self] genResponse, _ in
        guard let self else {
          completion(poiItems, poiEval)
          return
        }
        let genItems = genResponse?.mapItems ?? []
        if genItems.isEmpty {
          completion(poiItems, poiEval)
          return
        }
        var combined = poiItems
        var seenKeys = Set(poiItems.map { self.mapItemDedupKey($0) })
        for item in genItems {
          let key = self.mapItemDedupKey(item)
          if !seenKeys.contains(key) {
            seenKeys.insert(key)
            combined.append(item)
          }
        }
        let combinedInputs = self.makeCandidateInputs(from: combined)
        let combinedEval = MapKitPlaceScorer.evaluate(
          candidates: combinedInputs,
          expectedName: expectedName,
          anchor: anchor
        )
        completion(combined, combinedEval)
      }
    }
  }

  private func mapItemDedupKey(_ item: MKMapItem) -> String {
    let name = (item.name ?? "").lowercased()
    let lat = String(format: "%.4f", item.placemark.coordinate.latitude)
    let lng = String(format: "%.4f", item.placemark.coordinate.longitude)
    return "\(name)|\(lat)|\(lng)"
  }

  private func makeCandidateInputs(from items: [MKMapItem]) -> [MapKitCandidateInput] {
    return items.prefix(8).enumerated().map { idx, item in
      let placemark = item.placemark
      return MapKitCandidateInput(
        index: idx,
        name: item.name ?? "",
        address: formatMapKitAddress(placemark: placemark),
        thoroughfare: placemark.thoroughfare ?? "",
        subThoroughfare: placemark.subThoroughfare ?? "",
        postalCode: placemark.postalCode ?? "",
        isoCountryCode: placemark.isoCountryCode ?? "",
        country: placemark.country ?? "",
        latitude: placemark.coordinate.latitude,
        longitude: placemark.coordinate.longitude,
        pointOfInterestCategory: item.pointOfInterestCategory?.rawValue
      )
    }
  }

  private func buildMapKitPayload(items: [MKMapItem], evaluation: MapKitEvaluationResult) -> [String: Any] {
    let chosenIdx = evaluation.best?.index ?? 0
    let chosen = (chosenIdx >= 0 && chosenIdx < items.count) ? items[chosenIdx] : items[0]
    let placemark = chosen.placemark
    let address = evaluation.best?.address ?? formatMapKitAddress(placemark: placemark)

    let serializedCandidates: [[String: Any]] = evaluation.candidates.prefix(3).map { cand in
      return [
        "name": cand.name,
        "address": cand.address,
        "isoCountryCode": cand.isoCountryCode,
        "latitude": cand.latitude,
        "longitude": cand.longitude,
        "score": cand.score,
        "nameMatched": cand.nameMatched,
        "hasStreetNumberOrPostal": cand.hasStreetNumberOrPostal,
      ]
    }

    var payload: [String: Any] = [
      "latitude": placemark.coordinate.latitude,
      "longitude": placemark.coordinate.longitude,
      "address": address,
      "nameMatched": evaluation.best?.nameMatched ?? false,
      "confident": evaluation.confident,
      "score": evaluation.best?.score ?? 0.0,
      "multiFilial": evaluation.isMultiBranch,
      "candidates": serializedCandidates,
    ]
    if let reason = evaluation.discardReason {
      payload["discardReason"] = reason
    }
    if let name = chosen.name, !name.isEmpty {
      payload["name"] = name
    }
    if let thoroughfare = placemark.thoroughfare, !thoroughfare.isEmpty {
      payload["thoroughfare"] = thoroughfare
    }
    if let subThoroughfare = placemark.subThoroughfare, !subThoroughfare.isEmpty {
      payload["subThoroughfare"] = subThoroughfare
    }
    if let iso = placemark.isoCountryCode, !iso.isEmpty {
      payload["isoCountryCode"] = iso
    }
    if let country = placemark.country, !country.isEmpty {
      payload["country"] = country
    }
    return payload
  }

  private func formatMapKitAddress(placemark: MKPlacemark) -> String {
    if let postal = placemark.postalAddress {
      let formatted = CNPostalAddressFormatter.string(from: postal, style: .mailingAddress)
        .components(separatedBy: .newlines)
        .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        .filter { !$0.isEmpty }
        .joined(separator: ", ")
      if !formatted.isEmpty {
        return formatted
      }
    }
    var parts: [String] = []
    if let street = placemark.thoroughfare, !street.isEmpty {
      if let number = placemark.subThoroughfare, !number.isEmpty {
        parts.append("\(street), \(number)")
      } else {
        parts.append(street)
      }
    }
    if let subLocality = placemark.subLocality, !subLocality.isEmpty {
      parts.append(subLocality)
    }
    if let city = placemark.locality, !city.isEmpty {
      parts.append(city)
    }
    if let state = placemark.administrativeArea, !state.isEmpty {
      parts.append(state)
    }
    if let country = placemark.country, !country.isEmpty {
      parts.append(country)
    }
    return parts.joined(separator: ", ")
  }

  private func runVisionOcr(data: Data, completion: @escaping (String?) -> Void) {
    DispatchQueue.global(qos: .userInitiated).async { [weak self] in
      let text = self?.performVisionOcrSync(data: data)
      DispatchQueue.main.async {
        completion(text)
      }
    }
  }

  private func performVisionOcrSync(data: Data) -> String? {
    guard let image = UIImage(data: data), let cgImage = image.cgImage else {
      return nil
    }
    let request = VNRecognizeTextRequest()
    request.recognitionLevel = .accurate
    request.usesLanguageCorrection = true
    let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
    do {
      try handler.perform([request])
      let lines = (request.results ?? []).compactMap {
        $0.topCandidates(1).first?.string.trimmingCharacters(in: .whitespacesAndNewlines)
      }.filter { !$0.isEmpty }
      return lines.isEmpty ? nil : lines.joined(separator: "\n")
    } catch {
      return nil
    }
  }

  private func resizeToJpeg(data: Data, maxSide: CGFloat) -> Data? {
    guard let image = UIImage(data: data) else { return nil }
    let size = image.size
    let largest = max(size.width, size.height)
    let targetSize: CGSize
    if largest > maxSide, largest > 0 {
      let scale = maxSide / largest
      targetSize = CGSize(width: round(size.width * scale), height: round(size.height * scale))
    } else {
      targetSize = size
    }
    let renderer = UIGraphicsImageRenderer(size: targetSize)
    let rendered = renderer.image { _ in
      image.draw(in: CGRect(origin: .zero, size: targetSize))
    }
    return rendered.jpegData(compressionQuality: 0.82)
  }

  private func presentDocumentPicker(types: [UTType], result: @escaping FlutterResult) {
    if pendingResult != nil {
      result(FlutterError(code: "BUSY", message: "Picker already open", details: nil))
      return
    }
    guard let rootVC = UIApplication.shared.connectedScenes
      .compactMap({ $0 as? UIWindowScene })
      .flatMap({ $0.windows })
      .first(where: { $0.isKeyWindow })?.rootViewController else {
      result(nil)
      return
    }

    pendingResult = result
    let picker = UIDocumentPickerViewController(forOpeningContentTypes: types, asCopy: true)
    picker.delegate = self
    picker.allowsMultipleSelection = false
    rootVC.present(picker, animated: true)
  }

  func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
    let result = pendingResult
    pendingResult = nil
    guard let url = urls.first, let data = try? Data(contentsOf: url) else {
      result?(nil)
      return
    }
    let ext = url.pathExtension.lowercased()
    let mime: String
    switch ext {
    case "pdf": mime = "application/pdf"
    case "png": mime = "image/png"
    case "webp": mime = "image/webp"
    case "heic": mime = "image/heic"
    case "json", "sta": mime = "application/json"
    case "txt": mime = "text/plain"
    default: mime = "image/jpeg"
    }
    result?([
      "name": url.lastPathComponent,
      "mimeType": mime,
      "bytes": FlutterStandardTypedData(bytes: data)
    ])
  }

  func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
    let result = pendingResult
    pendingResult = nil
    result?(nil)
  }
}

private final class StaPdfViewerController: UIViewController {
  private let document: PDFDocument
  private let fileUrl: URL

  init(document: PDFDocument, fileUrl: URL, title: String) {
    self.document = document
    self.fileUrl = fileUrl
    super.init(nibName: nil, bundle: nil)
    self.title = title
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { nil }

  override func viewDidLoad() {
    super.viewDidLoad()
    view.backgroundColor = .systemBackground
    let pdfView = PDFView(frame: view.bounds)
    pdfView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
    pdfView.autoScales = true
    pdfView.document = document
    view.addSubview(pdfView)

    navigationItem.leftBarButtonItem = UIBarButtonItem(
      title: "Fechar",
      style: .plain,
      target: self,
      action: #selector(fechar)
    )
    navigationItem.rightBarButtonItem = UIBarButtonItem(
      barButtonSystemItem: .action,
      target: self,
      action: #selector(abrirFora)
    )
  }

  @objc private func fechar() {
    dismiss(animated: true)
  }

  @objc private func abrirFora() {
    let activity = UIActivityViewController(activityItems: [fileUrl], applicationActivities: nil)
    activity.popoverPresentationController?.barButtonItem = navigationItem.rightBarButtonItem
    present(activity, animated: true)
  }
}

struct MapKitCandidateInput {
  let index: Int
  let name: String
  let address: String
  let thoroughfare: String
  let subThoroughfare: String
  let postalCode: String
  let isoCountryCode: String
  let country: String
  let latitude: Double
  let longitude: Double
  let pointOfInterestCategory: String?
}

struct MapKitAnchorInput {
  let latitude: Double?
  let longitude: Double?
  let expectedCountryIso: String?
  let expectedCategory: String?
  let hasBranchHint: Bool
  let isChain: Bool

  init(
    latitude: Double?,
    longitude: Double?,
    expectedCountryIso: String?,
    expectedCategory: String?,
    hasBranchHint: Bool = true,
    isChain: Bool = true
  ) {
    self.latitude = latitude
    self.longitude = longitude
    self.expectedCountryIso = expectedCountryIso
    self.expectedCategory = expectedCategory
    self.hasBranchHint = hasBranchHint
    self.isChain = isChain
  }
}

struct MapKitRankedCandidate {
  let index: Int
  let name: String
  let address: String
  let postalCode: String
  let isoCountryCode: String
  let latitude: Double
  let longitude: Double
  let score: Double
  let nameSimilarity: Double
  let distanceKm: Double?
  let nameMatched: Bool
  let hasStreetNumberOrPostal: Bool
  let incompatibleCategory: Bool
}

struct MapKitEvaluationResult {
  let best: MapKitRankedCandidate?
  let candidates: [MapKitRankedCandidate]
  let confident: Bool
  let discardReason: String?
  let isMultiBranch: Bool

  init(
    best: MapKitRankedCandidate?,
    candidates: [MapKitRankedCandidate],
    confident: Bool,
    discardReason: String?,
    isMultiBranch: Bool = false
  ) {
    self.best = best
    self.candidates = candidates
    self.confident = confident
    self.discardReason = discardReason
    self.isMultiBranch = isMultiBranch
  }
}

enum MapKitPlaceScorer {
  static func shouldUseGpsForAnchor(
    gpsIso: String?,
    anchorIso: String?,
    isCountryOnlyAnchor: Bool,
    distanceKm: Double
  ) -> Bool {
    if isCountryOnlyAnchor {
      guard let gps = gpsIso?.trimmingCharacters(in: .whitespacesAndNewlines).uppercased(), !gps.isEmpty,
            let target = anchorIso?.trimmingCharacters(in: .whitespacesAndNewlines).uppercased(), !target.isEmpty else {
        return distanceKm <= 50.0
      }
      return gps == target
    }
    return distanceKm <= 50.0
  }

  static func evaluate(
    candidates: [MapKitCandidateInput],
    expectedName: String?,
    anchor: MapKitAnchorInput
  ) -> MapKitEvaluationResult {
    let expectedCountry = anchor.expectedCountryIso?
      .trimmingCharacters(in: .whitespacesAndNewlines)
      .uppercased()

    let countryFiltered = candidates.filter { cand in
      guard let expectedCountry, !expectedCountry.isEmpty else { return true }
      let candIso = cand.isoCountryCode.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
      if candIso.isEmpty { return true }
      return candIso == expectedCountry
    }

    if countryFiltered.isEmpty {
      return MapKitEvaluationResult(
        best: nil,
        candidates: [],
        confident: false,
        discardReason: candidates.isEmpty ? "sem_resultados" : "pais_divergente"
      )
    }

    let anchorLoc: CLLocation? = {
      if let lat = anchor.latitude, let lng = anchor.longitude, (lat != 0 || lng != 0) {
        return CLLocation(latitude: lat, longitude: lng)
      }
      return nil
    }()

    var ranked: [MapKitRankedCandidate] = countryFiltered.map { cand in
      let sim = computeNameSimilarity(expectedName: expectedName, candidateName: cand.name)
      let distKm: Double? = anchorLoc.map {
        CLLocation(latitude: cand.latitude, longitude: cand.longitude).distance(from: $0) / 1000.0
      }
      let hasStreetNumberOrPostal =
        !cand.subThoroughfare.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ||
        !cand.postalCode.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ||
        cand.address.rangeOfCharacter(from: .decimalDigits) != nil
      let catMatches = matchesCategory(expectedCategory: anchor.expectedCategory, poiCategory: cand.pointOfInterestCategory)
      let incompatibleCat = isIncompatibleCategory(
        expectedCategory: anchor.expectedCategory,
        poiCategory: cand.pointOfInterestCategory,
        candidateName: cand.name,
        expectedName: expectedName
      )

      let distPenalty = distKm.map { min($0 * 0.02, 1.2) } ?? 0.0
      let addressBonus = hasStreetNumberOrPostal ? 0.15 : 0.0
      let categoryBonus = catMatches ? 0.10 : 0.0
      let incompatiblePenalty = incompatibleCat ? 0.40 : 0.0
      let score = sim.similarity * 0.6 - distPenalty + addressBonus + categoryBonus - incompatiblePenalty

      return MapKitRankedCandidate(
        index: cand.index,
        name: cand.name,
        address: cand.address,
        postalCode: cand.postalCode,
        isoCountryCode: cand.isoCountryCode.uppercased(),
        latitude: cand.latitude,
        longitude: cand.longitude,
        score: score,
        nameSimilarity: sim.similarity,
        distanceKm: distKm,
        nameMatched: sim.matched,
        hasStreetNumberOrPostal: hasStreetNumberOrPostal,
        incompatibleCategory: incompatibleCat
      )
    }

    ranked.sort { lhs, rhs in
      if abs(lhs.score - rhs.score) > 0.0001 {
        return lhs.score > rhs.score
      }
      return (lhs.distanceKm ?? .infinity) < (rhs.distanceKm ?? .infinity)
    }

    guard let best = ranked.first else {
      return MapKitEvaluationResult(best: nil, candidates: [], confident: false, discardReason: "sem_resultados")
    }

    let hasExpectedName = !(expectedName?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true)
    let second = ranked.count > 1 ? ranked[1] : nil
    let sameClusterAsSecond = second != nil && best.nameMatched && second!.nameMatched && isSamePostalCluster(best, second!)
    let secondIsSubEntityOfBest = !anchor.isChain && second != nil && best.nameMatched && second!.nameMatched && best.nameSimilarity > second!.nameSimilarity && isSubEntityName(base: best.name, candidate: second!.name)
    let marginOk = second == nil ||
      (best.score - second!.score) >= 0.08 ||
      !second!.hasStreetNumberOrPostal ||
      sameClusterAsSecond ||
      secondIsSubEntityOfBest
    let distanceOk = best.distanceKm == nil || best.distanceKm! <= 80.0
    let multiBranch = anchor.isChain && hasExpectedName && best.nameMatched && hasMultipleDistinctBranches(in: ranked)

    var discardReason: String?
    if best.address.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !best.hasStreetNumberOrPostal {
      discardReason = "sem_numero_ou_cep"
    } else if hasExpectedName && !best.nameMatched {
      discardReason = "nome_divergente"
    } else if best.incompatibleCategory {
      discardReason = "categoria_incompativel"
    } else if !distanceOk {
      discardReason = "distancia_acima_limite"
    } else if multiBranch && !anchor.hasBranchHint {
      discardReason = "baixa_confianca"
    } else if best.score < 0.45 || !marginOk {
      discardReason = "baixa_confianca"
    }

    let confident = (discardReason == nil)
    return MapKitEvaluationResult(
      best: best,
      candidates: Array(ranked.prefix(3)),
      confident: confident,
      discardReason: discardReason,
      isMultiBranch: multiBranch && !anchor.hasBranchHint
    )
  }

  private static func normalizedPostalCode(_ raw: String) -> String {
    return raw.components(separatedBy: CharacterSet.alphanumerics.inverted)
      .joined()
      .uppercased()
  }

  private static func isSamePostalCluster(_ a: MapKitRankedCandidate, _ b: MapKitRankedCandidate) -> Bool {
    let cepA = normalizedPostalCode(a.postalCode)
    let cepB = normalizedPostalCode(b.postalCode)
    guard !cepA.isEmpty, cepA == cepB else { return false }
    let locA = CLLocation(latitude: a.latitude, longitude: a.longitude)
    let locB = CLLocation(latitude: b.latitude, longitude: b.longitude)
    return locA.distance(from: locB) <= 300.0
  }

  private static func hasMultipleDistinctBranches(in ranked: [MapKitRankedCandidate]) -> Bool {
    let matching = ranked.filter { $0.nameMatched && $0.hasStreetNumberOrPostal }
    guard matching.count >= 2 else { return false }
    var distinct: [MapKitRankedCandidate] = []
    for cand in matching {
      let candLoc = CLLocation(latitude: cand.latitude, longitude: cand.longitude)
      let sameAsExisting = distinct.contains { existing in
        if isSamePostalCluster(existing, cand) { return true }
        let existingLoc = CLLocation(latitude: existing.latitude, longitude: existing.longitude)
        return existingLoc.distance(from: candLoc) <= 300.0
      }
      if !sameAsExisting {
        distinct.append(cand)
        if distinct.count >= 2 { return true }
      }
    }
    return false
  }

  static func computeNameSimilarity(
    expectedName: String?,
    candidateName: String
  ) -> (similarity: Double, matched: Bool) {
    guard let expected = expectedName?.trimmingCharacters(in: .whitespacesAndNewlines), !expected.isEmpty else {
      return (0.0, false)
    }
    let locale = Locale(identifier: "en_US_POSIX")
    let normExpected = expected.folding(options: .diacriticInsensitive, locale: locale).lowercased()
    let normCandidate = candidateName.folding(options: .diacriticInsensitive, locale: locale).lowercased()
    guard !normCandidate.isEmpty else { return (0.0, false) }

    if normExpected == normCandidate {
      return (1.0, true)
    }

    let rawTokens = normExpected
      .components(separatedBy: CharacterSet.alphanumerics.inverted)
      .filter { $0.count >= 3 || ($0.count >= 2 && $0.allSatisfy(\.isNumber)) }
    let candidateWords = Set(
      normCandidate
        .components(separatedBy: CharacterSet.alphanumerics.inverted)
        .filter { !$0.isEmpty }
    )

    guard !rawTokens.isEmpty else {
      let matched = normCandidate.contains(normExpected) || normExpected.contains(normCandidate)
      return (matched ? 0.7 : 0.0, matched)
    }

    let genericTokens: Set<String> = [
      "cafe", "coffee", "bar", "pub", "bistro", "restaurant", "restaurante",
      "ramen", "sushi", "bakery", "shop", "store", "loja", "hotel", "hostel",
      "ryokan", "market", "mercado", "house", "kitchen", "shrine", "santuario",
      "temple", "templo", "castle", "castelo", "park", "parque", "museum",
      "museu", "tower", "torre", "station", "estacao", "bridge", "ponte",
      "osaka", "tokyo", "toquio", "kyoto", "nagoya", "shibuya", "shinjuku",
      "ginza", "asakusa", "harajuku", "akihabara", "namba", "dotonbori",
      "roppongi", "kichijoji", "japan", "japao"
    ]
    let placeTypeEquivalents: [String: Set<String>] = [
      "shrine": ["shrine", "jingu", "jinja", "taisha", "santuario"],
      "santuario": ["shrine", "jingu", "jinja", "taisha", "santuario"],
      "temple": ["temple", "templo", "ji", "tera", "dera"],
      "templo": ["temple", "templo", "ji", "tera", "dera"],
      "castle": ["castle", "castelo", "jo"],
      "castelo": ["castle", "castelo", "jo"],
      "park": ["park", "parque", "koen"],
      "parque": ["park", "parque", "koen"],
      "museum": ["museum", "museu", "hakubutsukan"],
      "museu": ["museum", "museu", "hakubutsukan"],
      "tower": ["tower", "torre"],
      "torre": ["tower", "torre"],
      "station": ["station", "estacao", "eki"],
      "estacao": ["station", "estacao", "eki"],
      "market": ["market", "mercado", "ichiba"],
      "mercado": ["market", "mercado", "ichiba"],
      "bridge": ["bridge", "ponte", "bashi", "hashi"],
      "ponte": ["bridge", "ponte", "bashi", "hashi"]
    ]

    var hits = 0
    var distinctiveCount = 0
    var distinctiveHits = 0
    for token in rawTokens {
      let isDistinctive = !genericTokens.contains(token)
      if isDistinctive { distinctiveCount += 1 }
      var hit: Bool
      if token.count < 4 {
        hit = candidateWords.contains(token)
      } else {
        hit = candidateWords.contains(token) || normCandidate.contains(token)
      }
      if !hit, let equivalents = placeTypeEquivalents[token] {
        hit = !candidateWords.isDisjoint(with: equivalents)
      }
      if hit {
        hits += 1
        if isDistinctive { distinctiveHits += 1 }
      }
    }

    if distinctiveCount > 0 && distinctiveHits == 0 {
      return (0.0, false)
    }

    let recall = Double(hits) / Double(rawTokens.count)
    let extraTokens = max(0, candidateWords.count - hits)
    let extraPenalty = min(Double(extraTokens) * 0.08, 0.30)
    return (max(0.0, recall - extraPenalty), hits > 0)
  }

  private static func isSubEntityName(base: String, candidate: String) -> Bool {
    let locale = Locale(identifier: "en_US_POSIX")
    let baseWords = Set(
      base.folding(options: .diacriticInsensitive, locale: locale)
        .lowercased()
        .components(separatedBy: CharacterSet.alphanumerics.inverted)
        .filter { !$0.isEmpty }
    )
    let candWords = Set(
      candidate.folding(options: .diacriticInsensitive, locale: locale)
        .lowercased()
        .components(separatedBy: CharacterSet.alphanumerics.inverted)
        .filter { !$0.isEmpty }
    )
    return !baseWords.isEmpty && candWords.count > baseWords.count && baseWords.isSubset(of: candWords)
  }

  static func isIncompatibleCategory(
    expectedCategory: String?,
    poiCategory: String?,
    candidateName: String,
    expectedName: String?
  ) -> Bool {
    guard let expected = expectedCategory?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(),
          !expected.isEmpty,
          expected != "hospedagem" else {
      return false
    }
    let expectedLower = (expectedName ?? "").lowercased()
    let poi = (poiCategory ?? "").lowercased()
    let candLower = candidateName.lowercased()

    if !(expectedLower.contains("hotel") || expectedLower.contains("hostel") || expectedLower.contains("ryokan")) {
      if poi.contains("hotel") ||
         candLower.range(of: #"\b(hotel|hostel|ryokan)\b"#, options: .regularExpression) != nil {
        return true
      }
    }

    if expected == "atracao" || expected == "experiencia" || expected == "pontodeinteresse" || expected == "compras" {
      let expectedMentionsFood = expectedLower.range(
        of: #"\b(restaurant|restaurante|cafe|café|coffee|bar|pub|bistro|bakery|padaria|ramen|sushi|izakaya)\b"#,
        options: .regularExpression
      ) != nil
      if !expectedMentionsFood &&
         (poi.contains("restaurant") || poi.contains("cafe") || poi.contains("bakery") ||
          poi.contains("nightlife") || poi.contains("foodmarket") || poi.contains("brewery") ||
          poi.contains("winery")) {
        return true
      }
      if poi.contains("school") || poi.contains("university") || poi.contains("hospital") ||
         poi.contains("police") || poi.contains("firestation") || poi.contains("postoffice") ||
         poi.contains("atm") || poi.contains("bank") || poi.contains("gasstation") ||
         poi.contains("evcharger") || poi.contains("carrental") || poi.contains("laundry") {
        return true
      }
    }
    return false
  }

  static func matchesCategory(expectedCategory: String?, poiCategory: String?) -> Bool {
    guard let expected = expectedCategory?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(),
          !expected.isEmpty,
          let poi = poiCategory?.lowercased(),
          !poi.isEmpty else {
      return false
    }
    switch expected {
    case "gastronomia", "comida":
      return poi.contains("restaurant") || poi.contains("cafe") || poi.contains("bakery") ||
        poi.contains("foodmarket") || poi.contains("brewery") || poi.contains("winery")
    case "compras":
      return poi.contains("store")
    case "hospedagem":
      return poi.contains("hotel")
    case "transporte":
      return poi.contains("publictransport") || poi.contains("airport") || poi.contains("parking") ||
        poi.contains("evcharger") || poi.contains("gasstation")
    case "atracao", "experiencia", "pontodeinteresse":
      return poi.contains("museum") || poi.contains("park") || poi.contains("aquarium") ||
        poi.contains("zoo") || poi.contains("theater") || poi.contains("library") ||
        poi.contains("marina") || poi.contains("beach") || poi.contains("stadium") ||
        poi.contains("landmark") || poi.contains("monument")
    default:
      return false
    }
  }
}
