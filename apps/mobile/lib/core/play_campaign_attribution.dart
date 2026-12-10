import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'android_rescuer_acquisition.dart';

typedef _Campaign = ({String source, String medium, String campaign});

/// Reports a known manual Play campaign once, soon after its original install.
class PlayCampaignAttribution {
  PlayCampaignAttribution(
    this.preferences,
    String namespace, {
    required this.readFreshInstall,
    required this.send,
    this.now = DateTime.now,
  }) : _stateKey = 'dopmi.$namespace.play_campaign_attribution';

  final SharedPreferences preferences;
  final String _stateKey;
  final Future<PlayInstall?> Function() readFreshInstall;
  final Future<void> Function({
    required String source,
    required String medium,
    required String campaign,
  })
  send;
  final DateTime Function() now;
  Future<void> _pending = Future.value();

  static const _finished = 'finished';
  static const _qaCampaign = 'dopmi_ga4_play_first_open_v1';
  // Dopmi limits manual attribution to the first hour of a new installation.
  static const _installWindow = Duration(hours: 1);

  static bool _fresh(PlayInstall install, DateTime at) {
    final age = at.millisecondsSinceEpoch ~/ 1000 - install.installedAtSeconds;
    return install.clickedAtSeconds > 0 &&
        install.clickedAtSeconds <= install.installedAtSeconds &&
        age >= 0 &&
        age < _installWindow.inSeconds;
  }

  _Campaign? _campaign(PlayInstall install, DateTime at) {
    if (!_fresh(install, at)) return null;
    final name = AndroidRescuerAcquisition.publicVariantCampaignName(
      install,
      at,
    );
    if (name != null) {
      return (source: 'facebook', medium: 'organic_comment', campaign: name);
    }
    if (install.referrer.length > 512 || install.referrer.contains('#')) {
      return null;
    }
    final params = Uri.parse('?${install.referrer}').queryParametersAll;
    if (params.length != 3 ||
        params.values.any((values) => values.length != 1) ||
        params['utm_source']?.single != 'dopmi_qa' ||
        params['utm_medium']?.single != 'qa' ||
        params['utm_campaign']?.single != _qaCampaign) {
      return null;
    }
    return (source: 'dopmi_qa', medium: 'qa', campaign: _qaCampaign);
  }

  Future<void> record({
    required String owner,
    required bool Function() stillEligible,
  }) {
    _pending = _pending
        .then((_) async {
          if (!stillEligible()) return;
          final claim = sha256.convert(utf8.encode(owner)).toString();
          final state = preferences.getString(_stateKey);
          if (state != null && state != claim) return;
          // Bind the first consented reader before any Play call. A timeout or
          // process restart may retry for this same owner, never a second account.
          if (!await preferences.setString(_stateKey, claim)) return;
          if (!stillEligible()) return;

          final install = await readFreshInstall();
          // A same-owner refresh temporarily closes this consent epoch. Drop its
          // data and let the next verified opt-in read Play again for this owner.
          if (!stillEligible()) return;
          _Campaign? campaign;
          if (install != null) {
            try {
              campaign = _campaign(install, now());
            } on FormatException {
              // Malformed Play data never reaches analytics.
            } on ArgumentError {
              // Invalid percent-encoded query data is also ineligible.
            }
          }
          if (preferences.getString(_stateKey) != claim) return;
          // The SDK has no idempotency key or delivery receipt. Consume the claim
          // before calling it, including when an exception leaves delivery unclear.
          if (!await preferences.setString(_stateKey, _finished)) return;
          if (campaign == null || !_fresh(install!, now())) return;
          if (!stillEligible()) {
            // No SDK call has started. Only this owner can retry with a fresh read.
            await preferences.setString(_stateKey, claim);
            return;
          }
          await send(
            source: campaign.source,
            medium: campaign.medium,
            campaign: campaign.campaign,
          );
        })
        .catchError((Object _) {
          // Optional acquisition cannot block the product or change its consent.
        });
    return _pending;
  }
}
