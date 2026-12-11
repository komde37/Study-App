import 'package:flutter/widgets.dart' show StringCharacters;

/// 글 칸이 받는 길이예요. database.dart의 withLength(1차부터 같아요)와 맞춰 두세요.
///
/// drift는 Dart 문자열 길이(UTF-16 단위)로 세서 이모지 하나가 2 이상으로 세어지고, 넘으면 저장이 실패해요.
/// 입력 칸(maxLength)은 보이는 글자로 세서, 이모지가 섞이면 칸은 통과해도 저장에서 걸려요.
/// 서버(char_length, 코드 포인트)보다 엄격해서 여기를 지키면 서버도 받아요.
abstract final class TextLimits {
  static const subjectName = 20;
  static const taskTitle = 60;
  static const noteBody = 200;

  /// 서버로 가는 설정 값(다가오는 날 이름 등). 이 폰의 표에는 제한이 없지만 서버는 200을 넘으면 거절해요.
  static const settingValue = 200;

  /// [text]를 UTF-16 [max] 단위 안으로 잘라요. 보이는 글자(이모지 묶음) 중간은 되도록 자르지 않아요.
  static String clip(String text, int max) {
    if (text.length <= max) return text;
    final out = StringBuffer();
    for (final ch in text.characters) {
      if (out.length + ch.length > max) break;
      out.write(ch);
    }
    final clipped = out.toString().trimRight();
    if (clipped.isNotEmpty) return clipped;
    // 보이는 글자 하나가 [max]보다 길면(아주 드물어요) 코드 포인트로 잘라요. 빈 글은 저장할 수 없어요.
    final runes = StringBuffer();
    for (final r in text.runes) {
      final c = String.fromCharCode(r);
      if (runes.length + c.length > max) break;
      runes.write(c);
    }
    return runes.toString();
  }
}
