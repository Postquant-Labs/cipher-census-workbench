package com.harrowvale.dispatch.edi;

import java.security.GeneralSecurityException;
import java.security.PrivateKey;
import java.security.PublicKey;
import java.security.Signature;
import java.security.interfaces.RSAPrivateKey;

/**
 * Signs outbound EDI messages with Harrow &amp; Vale's RSA key, and verifies
 * inbound ones with the trading partner's key. The algorithm is agreed with
 * every trading partner, so it changes only when they all can verify it.
 */
public final class EdiSigner {
  /** The signature algorithm agreed with our trading partners. */
  static final String SIGNATURE_ALGORITHM = "SHA1withRSA";

  private final PrivateKey key;

  public EdiSigner(PrivateKey key) {
    if (!(key instanceof RSAPrivateKey)) {
      throw new IllegalArgumentException("the EDI signing key must be RSA");
    }
    this.key = key;
  }

  public byte[] sign(EdiMessage message) {
    try {
      Signature signature = Signature.getInstance(SIGNATURE_ALGORITHM);
      signature.initSign(key);
      signature.update(message.bytes());
      return signature.sign();
    } catch (GeneralSecurityException e) {
      throw new IllegalStateException("could not sign EDI message", e);
    }
  }

  public static boolean verify(EdiMessage message, byte[] signatureBytes, PublicKey partnerKey)
      throws GeneralSecurityException {
    Signature signature = Signature.getInstance(SIGNATURE_ALGORITHM);
    signature.initVerify(partnerKey);
    signature.update(message.bytes());
    return signature.verify(signatureBytes);
  }
}
