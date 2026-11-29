import Foundation

/// What a person would name a trait — FR-11.2's "one entry per thing a person
/// would name, not per number the app keeps".
///
/// `ScalarTrait` is the app's bookkeeping: the time of year is four harmonics
/// plus two hemisphere-corrected ones, the sun's height is a polynomial basis,
/// and a photo's shape is a magnitude and a direction. None of that is a thing
/// a user can have an opinion about; "the season" is. A group is the set of
/// `ScalarTrait`s that together carry one nameable thing, and switching the
/// group off silences all of them at once (`PreferenceRanker.ScoringMask`).
///
/// Every `ScalarTrait` belongs to exactly one group (`ScalarTrait.group` is an
/// exhaustive switch, so a trait added without one does not compile), which is
/// what keeps the settings' list complete as the trait set grows (FR-11.2:
/// "growing as the traits and the library do"). The feature print — how the
/// photo looks as a whole, scene and mood — is the one non-scalar entry,
/// `.overallLook`; places are entries of their own and are not groups (see
/// `PreferenceRanker.TraitEntry`).
///
/// Raw values are part of a switch's persisted identity
/// (`TraitSwitch.id`), which travels between devices (FR-9.1): never renamed.
nonisolated enum TraitGroup: String, CaseIterable, Identifiable, Sendable {
    case overallLook
    case aesthetics
    case favorite
    case levelHorizon
    case resolution
    case photoShape
    case season
    case latitude
    case sunHeight
    case timeOfDay
    case sunDirection
    case altitude
    case photoAge
    case panorama
    case hdr
    case portraitMode
    case livePhoto
    case peopleInFrame
    case subjectSize
    case subjectCentred
    case brightness
    case vividness
    case foreground
    case foregroundObjects
    case animals
    case textInFrame

    var id: String { rawValue }

    /// The switch identity: stable, device-independent, what an
    /// `AdjustmentRecord` is filed under.
    var switchID: String { "trait:\(rawValue)" }

    var title: String {
        switch self {
        case .overallLook: "Overall look"
        case .aesthetics: "Apple’s quality rating"
        case .favorite: "Favorites"
        case .levelHorizon: "Level horizon"
        case .resolution: "Resolution"
        case .photoShape: "Shape of the photo"
        case .season: "Time of year"
        case .latitude: "North or south"
        case .sunHeight: "Height of the sun"
        case .timeOfDay: "Morning or evening"
        case .sunDirection: "Which way the sun was"
        case .altitude: "Altitude"
        case .photoAge: "How old the photo is"
        case .panorama: "Panoramas"
        case .hdr: "HDR photos"
        case .portraitMode: "Portrait-mode photos"
        case .livePhoto: "Live Photos"
        case .peopleInFrame: "People in the frame"
        case .subjectSize: "Size of the main subject"
        case .subjectCentred: "Centred subject"
        case .brightness: "Brightness"
        case .vividness: "Vividness of colour"
        case .foreground: "Amount of foreground"
        case .foregroundObjects: "Number of foreground objects"
        case .animals: "Animals in the frame"
        case .textInFrame: "Text in the frame"
        }
    }

    /// What the entry covers, in a line — told apart from every other.
    var detail: String {
        switch self {
        case .overallLook: "What the photo shows as a whole: its scene, mood and composition."
        case .aesthetics: "How well taken and appealing Apple’s model rates the photo."
        case .favorite: "Whether you have hearted the photo in Photos."
        case .levelHorizon: "How level the horizon is."
        case .resolution: "How many pixels the photo has."
        case .photoShape: "How far the photo’s proportions are from a desktop’s, and which way."
        case .season: "The season the photo was taken in, for where on Earth it was taken."
        case .latitude: "How far north or south of the equator it was taken."
        case .sunHeight: "How high the sun stood, from night to golden hour to noon."
        case .timeOfDay: "Whether the light was a morning light or an evening one."
        case .sunDirection: "Whether the camera faced the sun, or had it behind."
        case .altitude: "How high above sea level it was taken."
        case .photoAge: "The year the photo was taken."
        case .panorama: "Whether Photos marks it as a panorama."
        case .hdr: "Whether Photos marks it as HDR."
        case .portraitMode: "Whether Photos marks it as depth-effect (Portrait mode)."
        case .livePhoto: "Whether it is a Live Photo."
        case .peopleInFrame: "How tall the tallest person is in the frame."
        case .subjectSize: "How much of the frame the main subject fills."
        case .subjectCentred: "How close to the middle the main subject sits."
        case .brightness: "How light or dark the photo is overall."
        case .vividness: "How muted or vivid its colours are."
        case .foreground: "How much of the frame is objects in front of the background."
        case .foregroundObjects: "How many separate objects stand in front of the background."
        case .animals: "How tall the tallest animal is in the frame."
        case .textInFrame: "How much of the frame is text — signs, watermarks, timestamps."
        }
    }

    /// For a group that leans one way, what a positive weight favors — read as
    /// "for …" and, when negative, "against …". Nil for groups that are shapes
    /// rather than directions (a season, a sun, a look): those have no single
    /// "more" to be for or against (FR-11.2: "where it leans one way").
    var leanSubject: String? {
        switch self {
        case .aesthetics: "photos Apple rates higher"
        case .favorite: "favorites"
        case .levelHorizon: "level horizons"
        case .resolution: "more pixels"
        case .latitude: "photos taken farther north"
        case .altitude: "higher altitude"
        case .photoAge: "newer photos"
        case .panorama: "panoramas"
        case .hdr: "HDR photos"
        case .portraitMode: "Portrait-mode photos"
        case .livePhoto: "Live Photos"
        case .peopleInFrame: "people in the frame"
        case .subjectSize: "a larger main subject"
        case .subjectCentred: "a centred subject"
        case .brightness: "brighter photos"
        case .vividness: "more vivid colour"
        case .foreground: "more foreground"
        case .foregroundObjects: "more foreground objects"
        case .animals: "animals in the frame"
        case .textInFrame: "text in the frame"
        case .overallLook, .photoShape, .season, .sunHeight, .timeOfDay, .sunDirection: nil
        }
    }
}

extension ScalarTrait {
    /// The nameable thing this trait is a part of. Exhaustive on purpose — see
    /// `TraitGroup`.
    nonisolated var group: TraitGroup {
        switch self {
        case .aesthetics: .aesthetics
        case .levelness: .levelHorizon
        case .resolution: .resolution
        case .cropLoss, .aspectSkew: .photoShape
        case .seasonCos, .seasonSin, .seasonCos2, .seasonSin2, .localSeasonCos, .localSeasonSin: .season
        case .latitude: .latitude
        case .sunElevation, .sunElevation2, .sunElevation3: .sunHeight
        case .solarTimeCos, .solarTimeSin: .timeOfDay
        case .sunRelativeCos, .sunRelativeSin: .sunDirection
        case .altitude: .altitude
        case .captureEra: .photoAge
        case .isPanorama: .panorama
        case .isHDR: .hdr
        case .isDepthEffect: .portraitMode
        case .isLivePhoto: .livePhoto
        case .isFavorite: .favorite
        case .personProminence: .peopleInFrame
        case .subjectProminence: .subjectSize
        case .subjectCentrality: .subjectCentred
        case .luminance: .brightness
        case .colorfulness: .vividness
        case .foregroundCoverage: .foreground
        case .subjectCount: .foregroundObjects
        case .animalProminence: .animals
        case .textCoverage: .textInFrame
        }
    }
}

/// How FR-5.14's scales are named to the user, and keyed for a switch.
nonisolated enum PlaceScale: String, CaseIterable, Sendable {
    case fine, landscape, region, coarse, network

    /// The user's word for what kind of place it is — what tells "Georgia" the
    /// country from "Georgia" the town.
    var title: String {
        switch self {
        case .fine: "Town or park"
        case .landscape: "Landscape"
        case .region: "Region"
        case .coarse: "Country"
        case .network: "Place on Apple Maps"
        }
    }

    /// A place's switch identity: `place:<scale>:<name>` — exactly the
    /// ranker's own weight key behind a `place:` prefix.
    func switchID(for name: String) -> String { "place:\(rawValue):\(name)" }
}
