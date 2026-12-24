import 'dart:convert';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:encrypt/encrypt.dart';
import 'package:pointycastle/export.dart' show HMac, PBKDF2KeyDerivator, Pbkdf2Parameters, SHA256Digest;

/// The encryption of an export: the encrypter of its texts, and the parameters to store in it.
typedef ExportEncryption = ({Encrypter encrypter, Map<String, dynamic> parameters});

/// Utilities for AES encryption and decryption of strings based on a user provided password.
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

  /// Returns the encryption to use for a new export with the [password], with a new random salt.
  ///
  /// The key is derived in an isolate, so that the interface doesn't freeze.
  Future<ExportEncryption> forExport(String password) async {
    final salt = SecureRandom(_saltLength).bytes;
    final key = await Isolate.run(() => _deriveKey(password, salt, _keyDerivationIterations));

    return (
      encrypter: _encrypter(Key(key), AESMode.gcm),
      parameters: {
        'cipher': _cipher,
        'kdf': _keyDerivationFunction,
        'iterations': _keyDerivationIterations,
        'salt': base64.encode(salt),
      },
    );
  }

  /// Returns the encrypter to read an export encrypted with the [password] and the encryption [parameters].
  ///
  /// If [parameters] is `null`, the export was made before version 2.4.0 and the [password] is the key itself.
  ///
  /// Throws a [FormatException] if the [parameters] are invalid, or if the [password] can't be the key of an older
  /// export.
  Future<Encrypter> forImport(String password, Object? parameters) async {
    if (parameters == null) {
      return _legacyEncrypter(password);
    }

    if (parameters is! Map<String, dynamic>) {
      throw const FormatException('The encryption parameters of the export are not a map');
    }

    final cipher = parameters['cipher'];
    final kdf = parameters['kdf'];
    final iterations = parameters['iterations'];
    final saltBase64 = parameters['salt'];

    if (cipher != _cipher ||
        kdf != _keyDerivationFunction ||
        iterations is! int ||
        iterations <= 0 ||
        iterations > _maximumKeyDerivationIterations ||
        saltBase64 is! String) {
      throw FormatException('The encryption parameters of the export are not supported: $cipher, $kdf, $iterations');
    }

    final salt = base64.decode(saltBase64);
    final key = await Isolate.run(() => _deriveKey(password, salt, iterations));

    return _encrypter(Key(key), AESMode.gcm);
  }

  /// Returns the encrypter of the exports made before version 2.4.0, whose key is the [password] itself.
  ///
  /// Throws a [FormatException] if the [password] isn't exactly 32 bytes long.
  Encrypter _legacyEncrypter(String password) {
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
  Encrypter _encrypter(Key key, AESMode mode) => Encrypter(AES(key, mode: mode));

  /// Returns the length of the initialization vector of the texts of the [encrypter], in bytes.
  int _ivLength(Encrypter encrypter) => (encrypter.algo as AES).mode == AESMode.gcm ? _gcmNonceLength : _cbcIvLength;

  /// Encrypts the [text] with the [encrypter], with a new random initialization vector.
  ///
  /// The initialization vector is stored before the cipher, both encoded in base64.
  String encrypt(Encrypter encrypter, String text) {
    final iv = IV.fromSecureRandom(_ivLength(encrypter));
    final cipher = encrypter.encrypt(text, iv: iv);

    return iv.base64 + cipher.base64;
  }

  /// Decrypts the [text] with the [encrypter].
  ///
  /// Throws if the [text] can't be decrypted. In GCM mode, this includes any wrong password or modified [text].
  String decrypt(Encrypter encrypter, String text) {
    // Base64 encodes each group of 3 bytes, the last one being padded, in 4 characters
    final ivBase64Length = (_ivLength(encrypter) / 3).ceil() * 4;
    final iv = IV.fromBase64(text.substring(0, ivBase64Length));

    return encrypter.decrypt64(text.substring(ivBase64Length), iv: iv);
  }
}

/// Derives a key from the [password] with PBKDF2-HMAC-SHA256, the [salt] and the number of [iterations].
Uint8List _deriveKey(String password, Uint8List salt, int iterations) {
  final derivator = PBKDF2KeyDerivator(HMac(SHA256Digest(), 64))
    ..init(Pbkdf2Parameters(salt, iterations, EncryptionUtils._keyLength));

  return derivator.process(Uint8List.fromList(utf8.encode(password)));
}
