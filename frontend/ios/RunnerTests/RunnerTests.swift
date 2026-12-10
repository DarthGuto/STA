import Flutter
import Testing
import UIKit
@testable import Runner

struct RunnerTests {

  @Test func chaCafeDoRejeitaChattanoogaPorPaisEPalavraInteira() {
    let chattanooga = MapKitCandidateInput(
      index: 0,
      name: "Aeroporto Metropolitano Chattanooga",
      address: "1001 Airport Rd, Unit 14, Chattanooga TN 37421, United States",
      thoroughfare: "Airport Rd",
      subThoroughfare: "1001",
      postalCode: "37421",
      isoCountryCode: "US",
      country: "United States",
      latitude: 35.0353,
      longitude: -85.2038,
      pointOfInterestCategory: "MKPOICategoryAirport"
    )

    let evalComPais = MapKitPlaceScorer.evaluate(
      candidates: [chattanooga],
      expectedName: "Cha Cafe Do",
      anchor: MapKitAnchorInput(
        latitude: 35.6595,
        longitude: 139.7004,
        expectedCountryIso: "JP",
        expectedCategory: "gastronomia"
      )
    )
    #expect(!evalComPais.confident)
    #expect(evalComPais.discardReason == "pais_divergente")

    let evalSemPais = MapKitPlaceScorer.evaluate(
      candidates: [chattanooga],
      expectedName: "Cha Cafe Do",
      anchor: MapKitAnchorInput(
        latitude: 35.6595,
        longitude: 139.7004,
        expectedCountryIso: nil,
        expectedCategory: "gastronomia"
      )
    )
    #expect(!evalSemPais.confident)
    #expect(evalSemPais.best?.nameMatched == false)
  }

  @Test func flippersShibuyaResolveComAltaConfianca() {
    let flippers = MapKitCandidateInput(
      index: 0,
      name: "Flipper's",
      address: "150-0041, 東京都 渋谷区, 神南1丁目15-5 神南プラザビル1F, 日本",
      thoroughfare: "神南1丁目",
      subThoroughfare: "15-5",
      postalCode: "150-0041",
      isoCountryCode: "JP",
      country: "日本",
      latitude: 35.6626,
      longitude: 139.7007,
      pointOfInterestCategory: "MKPOICategoryCafe"
    )

    let eval = MapKitPlaceScorer.evaluate(
      candidates: [flippers],
      expectedName: "Flipper's",
      anchor: MapKitAnchorInput(
        latitude: 35.6595,
        longitude: 139.7004,
        expectedCountryIso: "JP",
        expectedCategory: "gastronomia"
      )
    )
    #expect(eval.confident)
    #expect(eval.best?.nameMatched == true)
    #expect((eval.best?.score ?? 0) >= 0.7)
  }

  @Test func abcMartComDuasUnidadesProximasPedeConfirmacao() {
    let filialA = MapKitCandidateInput(
      index: 0,
      name: "ABC-Mart Grand Stage",
      address: "150-0042, 東京都 渋谷区, 宇田川町28-6",
      thoroughfare: "宇田川町",
      subThoroughfare: "28-6",
      postalCode: "150-0042",
      isoCountryCode: "JP",
      country: "日本",
      latitude: 35.6602,
      longitude: 139.6989,
      pointOfInterestCategory: "MKPOICategoryStore"
    )
    let filialB = MapKitCandidateInput(
      index: 1,
      name: "ABC-Mart Shibuya",
      address: "150-0041, 東京都 渋谷区, 神南1丁目20-15",
      thoroughfare: "神南1丁目",
      subThoroughfare: "20-15",
      postalCode: "150-0041",
      isoCountryCode: "JP",
      country: "日本",
      latitude: 35.6615,
      longitude: 139.7001,
      pointOfInterestCategory: "MKPOICategoryStore"
    )

    let eval = MapKitPlaceScorer.evaluate(
      candidates: [filialA, filialB],
      expectedName: "ABC-Mart",
      anchor: MapKitAnchorInput(
        latitude: 35.6595,
        longitude: 139.7004,
        expectedCountryIso: "JP",
        expectedCategory: "compras"
      )
    )
    #expect(!eval.confident)
    #expect(eval.discardReason == "baixa_confianca")
    #expect(eval.candidates.count == 2)
  }

  @Test func hakataFuryuSemNumeroOuCepEhDescartado() {
    let semNumero = MapKitCandidateInput(
      index: 0,
      name: "Hakata Furyu",
      address: "Shibuya-ku, Tokyo, Japan",
      thoroughfare: "",
      subThoroughfare: "",
      postalCode: "",
      isoCountryCode: "JP",
      country: "Japan",
      latitude: 35.6595,
      longitude: 139.7004,
      pointOfInterestCategory: "MKPOICategoryRestaurant"
    )

    let eval = MapKitPlaceScorer.evaluate(
      candidates: [semNumero],
      expectedName: "Hakata Furyu",
      anchor: MapKitAnchorInput(
        latitude: 35.6595,
        longitude: 139.7004,
        expectedCountryIso: "JP",
        expectedCategory: "gastronomia"
      )
    )
    #expect(!eval.confident)
    #expect(eval.discardReason == "sem_numero_ou_cep")
  }

  @Test func distanciaAcimaDoLimiteNaoConfiaEmOutraCidade() {
    let osakaItem = MapKitCandidateInput(
      index: 0,
      name: "Namba Cafe",
      address: "542-0076, 大阪府 大阪市中央区, 難波1丁目5-1",
      thoroughfare: "難波1丁目",
      subThoroughfare: "5-1",
      postalCode: "542-0076",
      isoCountryCode: "JP",
      country: "日本",
      latitude: 34.6669,
      longitude: 135.5013,
      pointOfInterestCategory: "MKPOICategoryCafe"
    )

    let eval = MapKitPlaceScorer.evaluate(
      candidates: [osakaItem],
      expectedName: "Namba Cafe",
      anchor: MapKitAnchorInput(
        latitude: 35.6595,
        longitude: 139.7004,
        expectedCountryIso: "JP",
        expectedCategory: "gastronomia"
      )
    )
    #expect(!eval.confident)
    #expect(eval.discardReason == "distancia_acima_limite")
  }

  @Test func gpsParaAncoraDePaisUsaMesmoPaisEIgnoraOutroPais() {
    #expect(
      MapKitPlaceScorer.shouldUseGpsForAnchor(
        gpsIso: "JP",
        anchorIso: "JP",
        isCountryOnlyAnchor: true,
        distanceKm: 220.0
      )
    )
    #expect(
      !MapKitPlaceScorer.shouldUseGpsForAnchor(
        gpsIso: "BR",
        anchorIso: "JP",
        isCountryOnlyAnchor: true,
        distanceKm: 18500.0
      )
    )
    #expect(
      !MapKitPlaceScorer.shouldUseGpsForAnchor(
        gpsIso: "JP",
        anchorIso: "JP",
        isCountryOnlyAnchor: false,
        distanceKm: 400.0
      )
    )
    #expect(
      MapKitPlaceScorer.shouldUseGpsForAnchor(
        gpsIso: "JP",
        anchorIso: "JP",
        isCountryOnlyAnchor: false,
        distanceKm: 12.0
      )
    )
  }
}
