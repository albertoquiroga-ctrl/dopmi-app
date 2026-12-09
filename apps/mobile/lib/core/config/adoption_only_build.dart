import 'package:flutter/foundation.dart';

/// A distribution profile that exposes the adoption experience only.
const adoptionOnlyBuild = bool.fromEnvironment('DOPMI_ADOPTION_ONLY');

const _storeReviewRequested = bool.fromEnvironment('DOPMI_STORE_REVIEW');
const _storeAmazonPublicRequested = bool.fromEnvironment(
  'DOPMI_STORE_AMAZON_PUBLIC',
);
const _storeProductionProfile =
    adoptionOnlyBuild &&
    String.fromEnvironment('DOPMI_ENVIRONMENT') == 'production';

/// Selects the Amazon México catalog for the internal Android review build.
const storeReviewBuild =
    _storeProductionProfile &&
    _storeReviewRequested &&
    !_storeAmazonPublicRequested;

bool get storeReviewAvailable =>
    storeReviewBuild &&
    !kIsWeb &&
    defaultTargetPlatform == TargetPlatform.android;

/// Selects the public Amazon México catalog in the production adoption app.
const storeAmazonPublicBuild =
    _storeProductionProfile &&
    _storeAmazonPublicRequested &&
    !_storeReviewRequested;

// Release channels bind public contributions to the matching mobile platform.
// The original adoption-only and internal Store builds keep their own behavior.
const _publicSupport = String.fromEnvironment('DOPMI_PUBLIC_SUPPORT');

bool get externalSupportAvailable =>
    storeAmazonPublicBuild &&
    !kIsWeb &&
    _publicSupport == 'ios-web' &&
    defaultTargetPlatform == TargetPlatform.iOS;

bool get publicSupportAvailable =>
    externalSupportAvailable ||
    (storeAmazonPublicBuild &&
        !kIsWeb &&
        _publicSupport == 'android' &&
        defaultTargetPlatform == TargetPlatform.android);

bool get supportFeaturesAvailable =>
    !adoptionOnlyBuild || publicSupportAvailable;

bool get storeAmazonPublicAvailable =>
    storeAmazonPublicBuild &&
    !kIsWeb &&
    (defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS);

bool get storeAmazonAvailable =>
    storeAmazonPublicAvailable || storeReviewAvailable;
