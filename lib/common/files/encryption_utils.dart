import 'dart:convert';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:encrypt/encrypt.dart';
import 'package:pointycastle/export.dart' show HMac, PBKDF2KeyDerivator, Pbkdf2Parameters, SHA256Digest;

/// The encrypted notes of an export as JSON, and the parameters of the encryption to store in it.
typedef EncryptedNotes = ({List<Map<String, dynamic>> notes, Map<String, dynamic> parameters});

/// Utilities for AES encryption and decryption of the notes of the exports based on a user provided password.
///
/// The key derivation and the encryption are slow in Dart, so they run in an isolate to not freeze the interface. Only
/// JSON data is sent to it: the notes themselves can't be, and the logger, the preferences and the plugins aren't
/// available there.
///
/// Since version 2.4.0, the texts are encrypted with AES-256 in GCM mode, with a random nonce per text, so that a wrong
/// password or a modified text is detected. The key is derived from the password with PBKDF2-HMAC-SHA256 and a random
/// salt per export, so that the password can have any length. The parameters are stored in the export (see
/// [parametersKey]).
///
/// Older exports have no parameters: their texts are encrypted with AES-256 in CBC mode, with a random initialization
/// vector per text, and their key is the password itself, which must be exactly 32 characters long.
class EncryptionUtils {
  /// The key of the parameters of the encryption in the JSON exports.
  static const parametersKey = 'encryption';

  /// The name of the cipher in the parameters.
  static const _cipher = 'aes-256-gcm';

  /// The name of the key derivation function in the parameters.
  static const _keyDerivationFunction = 'pbkdf2-sha256';

  /// The number of iterations of the key derivation of the new exports.
  ///
  /// The derivation runs in Dart, so it's kept low enough to take a few seconds at most on a phone. Since it's stored
  /// in each export, it can be raised without breaking the older exports.
  static const _keyDerivationIterations = 100000;

  /// The maximum number of iterations accepted in an export to import.
  ///
  /// The derivation can't be canceled, so a corrupted or crafted export must not make it run forever.
  static const _maximumKeyDerivationIterations = 10000000;

  /// The length of the salt of the key derivation, in bytes.
  static const _saltLength = 16;

  /// The length of the key, in bytes (AES-256).
  static const _keyLength = 32;

  /// The length of the nonce of a text encrypted in GCM mode, in bytes.
  static const _gcmNonceLength = 12;

  /// The length of the initialization vector of a text encrypted in CBC mode, in bytes.
  static const _cbcIvLength = 16;

  /// Encrypts the title and the content of the [notes] of a new export, as JSON, with the [password].
  Future<EncryptedNotes> encryptNotes(String password, List<Map<String, dynamic>> notes) {
    return Isolate.run(() => _encryptNotes(password, notes));
  }

  /// Decrypts the title and the content of the [notes] of an export, as JSON, with the [password] and the encryption
  /// [parameters] of the export.
  ///
  /// If [parameters] is `null`, the export was made before version 2.4.0 and the [password] is the key itself.
  ///
  /// Throws if the [parameters] are invalid or if any text can't be decrypted. Except for the exports before 2.4.0,
  /// this includes any wrong password or modified text.
  Future<List<Map<String, dynamic>>> decryptNotes(String password, List<dynamic> notes, Object? parameters) {
    return Isolate.run(() => _decryptNotes(password, notes, parameters));
  }

  static EncryptedNotes _encryptNotes(String password, List<Map<String, dynamic>> notes) {
    // Derive a new key from the password, with a new salt, for each export
    final salt = SecureRandom(_saltLength).bytes;
    final encrypter = _encrypter(_deriveKey(password, salt, _keyDerivationIterations), AESMode.gcm);

    return (
      notes: [for (final note in notes) _mapTexts(note, (text) => _encrypt(encrypter, text))],
      parameters: {
        'cipher': _cipher,
        'kdf': _keyDerivationFunction,
        'iterations': _keyDerivationIterations,
        'salt': base64.encode(salt),
      },
    );
  }

  static List<Map<String, dynamic>> _decryptNotes(String password, List<dynamic> notes, Object? parameters) {
    final encrypter = _importEncrypter(password, parameters);

    return [for (final note in notes) _mapTexts(note as Map<String, dynamic>, (text) => _decrypt(encrypter, text))];
  }

  /// Returns a copy of the [note], as JSON, with its title and its content transformed by [transform].
  ///
  /// The title isn't transformed if it's empty. The content is the `texts` of a checklist, or the `content` of the
  /// other types.
  static Map<String, dynamic> _mapTexts(Map<String, dynamic> note, String Function(String text) transform) {
    final title = note['title'] as String;

    return {
      ...note,
      'title': title.isEmpty ? '' : transform(title),
      if (note.containsKey('texts'))
        'texts': [for (final text in note['texts'] as List) transform(text as String)]
      else
        'content': transform(note['content'] as String),
    };
  }

  /// Returns the encrypter to read an export encrypted with the [password] and the encryption [parameters].
  static Encrypter _importEncrypter(String password, Object? parameters) {
    if (parameters == null) {
      return _legacyEncrypter(password);
    }

    if (parameters is! Map<String, dynamic>) {
      throw const FormatException('The encryption parameters of the export are not a map');
    }

    final cipher = parameters['cipher'];
    final kdf = parameters['kdf'];
    final iterations = parameters['iterations'];
    final salt = parameters['salt'];

    if (cipher != _cipher ||
        kdf != _keyDerivationFunction ||
        iterations is! int ||
        iterations <= 0 ||
        iterations > _maximumKeyDerivationIterations ||
        salt is! String) {
      throw FormatException('The encryption parameters of the export are not supported: $cipher, $kdf, $iterations');
    }

    return _encrypter(_deriveKey(password, base64.decode(salt), iterations), AESMode.gcm);
  }

  /// Returns the encrypter of the exports made before version 2.4.0, whose key is the [password] itself.
  ///
  /// Throws a [FormatException] if the [password] isn't exactly 32 bytes long.
  static Encrypter _legacyEncrypter(String password) {
    final key = Key.fromUtf8(password);

    if (key.length != _keyLength) {
      throw FormatException('The password of an export before 2.4.0 must be 32 bytes long, not ${key.length}');
    }

    return _encrypter(key, AESMode.cbc);
  }

  /// Returns the AES encrypter with the [key] in the [mode].
  ///
  /// The default padding must be kept in GCM mode too: it isn't applied, but without it the `encrypt` package neither
  /// adds nor checks the authentication tag.
  static Encrypter _encrypter(Key key, AESMode mode) => Encrypter(AES(key, mode: mode));

  /// Encrypts the [text] of a new export with the [encrypter] in GCM mode, with a new random nonce.
  ///
  /// The nonce is stored before the cipher, both encoded in base64.
  static String _encrypt(Encrypter encrypter, String text) {
    final nonce = IV.fromSecureRandom(_gcmNonceLength);
    final cipher = encrypter.encrypt(text, iv: nonce);

    return nonce.base64 + cipher.base64;
  }

  /// Decrypts the [text] with the [encrypter].
  static String _decrypt(Encrypter encrypter, String text) {
    final ivLength = (encrypter.algo as AES).mode == AESMode.gcm ? _gcmNonceLength : _cbcIvLength;

    // Base64 encodes each group of 3 bytes, the last one being padded, in 4 characters
    final ivBase64Length = (ivLength / 3).ceil() * 4;
    final iv = IV.fromBase64(text.substring(0, ivBase64Length));

    return encrypter.decrypt64(text.substring(ivBase64Length), iv: iv);
  }

  /// Derives a key from the [password] with PBKDF2-HMAC-SHA256, the [salt] and the number of [iterations].
  static Key _deriveKey(String password, Uint8List salt, int iterations) {
    final derivator = PBKDF2KeyDerivator(HMac(SHA256Digest(), 64))
      ..init(Pbkdf2Parameters(salt, iterations, _keyLength));

    return Key(derivator.process(utf8.encode(password)));
  }
}
