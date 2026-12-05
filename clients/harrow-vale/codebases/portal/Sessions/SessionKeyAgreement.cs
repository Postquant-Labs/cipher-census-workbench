using System.Security.Cryptography;

namespace HarrowVale.Portal.Sessions;

/// <summary>The tracking widget's half of a session: its ephemeral public key.</summary>
public sealed record SessionHello(string SessionId, byte[] PublicKey);

/// <summary>The portal's half, returned to the widget.</summary>
public sealed record SessionAccepted(string SessionId, byte[] PublicKey);

/// <summary>
/// Agrees a per-session key with the customer's tracking widget: both sides
/// send an ephemeral ECDH public key, and the shared secret is hashed into
/// the AES-GCM key that encrypts the session's consignment updates.
/// </summary>
public sealed class SessionKeyAgreement
{
    private readonly Dictionary<string, byte[]> _sessionKeys = new();

    public SessionAccepted Accept(SessionHello hello)
    {
        using var ecdh = ECDiffieHellman.Create(ECCurve.NamedCurves.nistP384);
        using var widgetKey = ECDiffieHellman.Create();
        widgetKey.ImportSubjectPublicKeyInfo(hello.PublicKey, out _);

        var sessionKey = ecdh.DeriveKeyFromHash(widgetKey.PublicKey, HashAlgorithmName.SHA384);
        lock (_sessionKeys)
        {
            _sessionKeys[hello.SessionId] = sessionKey[..32];
        }
        return new SessionAccepted(hello.SessionId, ecdh.ExportSubjectPublicKeyInfo());
    }

    public byte[] Encrypt(string sessionId, byte[] plaintext)
    {
        byte[] key;
        lock (_sessionKeys)
        {
            key = _sessionKeys[sessionId];
        }
        var nonce = RandomNumberGenerator.GetBytes(AesGcm.NonceByteSizes.MaxSize);
        var ciphertext = new byte[plaintext.Length];
        var tag = new byte[AesGcm.TagByteSizes.MaxSize];
        using var aes = new AesGcm(key, tag.Length);
        aes.Encrypt(nonce, plaintext, ciphertext, tag);
        return [.. nonce, .. ciphertext, .. tag];
    }
}
