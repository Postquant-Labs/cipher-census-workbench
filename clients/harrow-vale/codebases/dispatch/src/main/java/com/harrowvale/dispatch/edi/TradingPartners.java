package com.harrowvale.dispatch.edi;

import java.io.IOException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.security.cert.X509Certificate;
import java.util.HashMap;
import java.util.List;
import java.util.Map;
import java.util.stream.Stream;

/** The trading partners dispatch exchanges EDI with, by interchange ID. */
public final class TradingPartners {
  private final Map<String, X509Certificate> certificates;

  private TradingPartners(Map<String, X509Certificate> certificates) {
    this.certificates = certificates;
  }

  /** Loads one certificate per partner: DIR/&lt;interchange-id&gt;.pem. */
  public static TradingPartners load(Path dir) throws IOException {
    List<Path> files;
    try (Stream<Path> listing = Files.list(dir)) {
      files = listing.filter(f -> f.toString().endsWith(".pem")).toList();
    }
    Map<String, X509Certificate> certificates = new HashMap<>();
    for (Path file : files) {
      String id = file.getFileName().toString().replaceFirst("\\.pem$", "");
      certificates.put(id, EdiKeys.loadCertificate(file));
    }
    return new TradingPartners(certificates);
  }

  public X509Certificate require(String interchangeId) {
    X509Certificate certificate = certificates.get(interchangeId);
    if (certificate == null) {
      throw new IllegalArgumentException("unknown trading partner " + interchangeId);
    }
    return certificate;
  }

  public int size() {
    return certificates.size();
  }
}
