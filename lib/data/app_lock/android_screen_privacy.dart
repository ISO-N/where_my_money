import 'package:flutter/services.dart';

import '../../domain/ports/screen_privacy.dart';

final class AndroidScreenPrivacy implements ScreenPrivacyPort {
  AndroidScreenPrivacy({
    this.channel = const MethodChannel('where_my_money/app_lock'),
  });

  final MethodChannel channel;

  @override
  Future<void> setSecureScreen(bool enabled) async {
    try {
      await channel.invokeMethod<void>('setSecureScreen', {'enabled': enabled});
    } on MissingPluginException catch (error) {
      throw ScreenPrivacyException(
        'Android screen privacy channel is unavailable.',
        cause: error,
      );
    } on PlatformException catch (error) {
      throw ScreenPrivacyException(
        error.message ?? 'FLAG_SECURE synchronization failed.',
        cause: error,
      );
    }
  }
}
