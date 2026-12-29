import 'package:licoup/src/application/state/application_signal.dart';
import 'package:licoup/src/contracts/presentation/prism_decision_cooling_off_preference.dart';

/// Owns the active [PrismDecisionCoolingOffPreference] and emits changes to
/// both Settings and mounted Prism decision cards.
final class PrismDecisionCoolingOffOwner extends ApplicationStateOwner {
  PrismDecisionCoolingOffOwner({
    PrismDecisionCoolingOffPreference preference =
        PrismDecisionCoolingOffPreference.defaults,
  }) : _preference = preference;

  PrismDecisionCoolingOffPreference _preference;

  PrismDecisionCoolingOffPreference get preference => _preference;

  bool replace(
    PrismDecisionCoolingOffPreference next, {
    ApplicationCause? cause,
  }) {
    if (_preference == next) return false;
    _preference = next;
    publishChange(cause);
    return true;
  }
}
