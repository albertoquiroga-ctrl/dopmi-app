import 'package:dopmi_mobile/core/config/adoption_only_build.dart';
import 'package:dopmi_mobile/features/payments/payment_environment.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const channel = String.fromEnvironment('DOPMI_PUBLIC_SUPPORT');
  const environment = PaymentEnvironment.compiled();

  test(
    'public support keeps Store and uses the payment channel for the device',
    () {
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      for (final platform in [
        TargetPlatform.android,
        TargetPlatform.iOS,
        TargetPlatform.windows,
      ]) {
        debugDefaultTargetPlatformOverride = platform;
        final android =
            platform == TargetPlatform.android && channel == 'android';
        final safari = platform == TargetPlatform.iOS && channel == 'ios-web';
        final supported = android || safari;
        expect(storeAmazonPublicAvailable, platform != TargetPlatform.windows);
        expect(supportFeaturesAvailable, supported);
        expect(externalSupportAvailable, safari);
        expect(environment.adoptionOnly, !supported);
        expect(environment.isValid, supported);
        expect(environment.guardianEnabled, supported);
        expect(
          environment.requireFinancialActions,
          supported ? returnsNormally : throwsFormatException,
        );
        expect(
          environment.requireInAppPayment,
          android ? returnsNormally : throwsFormatException,
        );
        expect(environment.nativeWalletsEnabled, false);
      }
    },
    skip: !adoptionOnlyBuild || !storeAmazonPublicBuild,
  );
}
