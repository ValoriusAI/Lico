import 'package:licoup/src/frontend/appearance/design_values.g.dart';

abstract final class ConversationHeaderGeometry {
  static const double avatarExtent = DsConversationHeaderGeometry.avatarExtent;
  static const double avatarMarkExtent =
      DsConversationHeaderGeometry.avatarMarkExtent;
  static const double capsuleInsetH =
      DsConversationHeaderGeometry.capsuleInsetH;
  static const double capsuleInsetV =
      DsConversationHeaderGeometry.capsuleInsetV;
  static const double capsulePadH = DsConversationHeaderGeometry.capsulePadH;
  static const double capsulePadV = DsConversationHeaderGeometry.capsulePadV;
  static const double capsuleButtonGap =
      DsConversationHeaderGeometry.capsuleButtonGap;
  static const double capsuleCornerRadius =
      DsConversationHeaderGeometry.capsuleCornerRadius;
  static const double composerAssistantExtent =
      DsConversationHeaderGeometry.composerAssistantExtent;
  static const double composerAssistantMarkExtent =
      DsConversationHeaderGeometry.composerAssistantMarkExtent;
  static const double rosterPadH = DsConversationHeaderGeometry.rosterPadH;
  static const double rosterExtent = avatarExtent + rosterPadH * 2;
  static const double rosterScrollbarThickness =
      DsConversationHeaderGeometry.rosterScrollbarThickness;
  static const double rosterMemberExtent = avatarExtent;
  static const double rosterQuotaRingThickness =
      DsConversationHeaderGeometry.rosterQuotaRingThickness;
  static const double rosterQuotaRingInset =
      DsConversationHeaderGeometry.rosterQuotaRingInset;
  static const double rosterQuotaAvatarExtent =
      rosterMemberExtent -
      (rosterQuotaRingThickness + rosterQuotaRingInset) * 2;
  static const double rosterQuotaAvatarMarkExtent =
      DsConversationHeaderGeometry.rosterQuotaAvatarMarkExtent;
  static const double rosterMemberGap =
      DsConversationHeaderGeometry.rosterMemberGap;
  static const double rosterVerticalInset =
      DsConversationHeaderGeometry.rosterVerticalInset;
}
