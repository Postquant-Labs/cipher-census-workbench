package com.harrowvale.dispatch;

import com.harrowvale.dispatch.edi.EdiKeys;
import com.harrowvale.dispatch.edi.EdiSigner;
import com.harrowvale.dispatch.edi.TradingPartners;
import java.io.IOException;
import java.io.InputStream;
import java.nio.file.Path;
import java.util.Properties;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;

/** Starts dispatch: loads the EDI key and the trading partners. */
public final class DispatchApplication {
  private static final Logger log = LoggerFactory.getLogger(DispatchApplication.class);

  private DispatchApplication() {}

  public static void main(String[] args) throws Exception {
    Properties config = loadConfig();
    Path keyPath = Path.of(setting(config, "DISPATCH_EDI_KEY", "edi.key"));
    Path partnersDir = Path.of(setting(config, "DISPATCH_PARTNERS", "edi.partners"));

    EdiSigner signer = new EdiSigner(EdiKeys.loadSigningKey(keyPath));
    TradingPartners partners = TradingPartners.load(partnersDir);
    log.info("dispatch ready: sender {}, {} trading partners",
        config.getProperty("edi.sender.id"), partners.size());
    new Dispatcher(signer, partners).run();
  }

  private static Properties loadConfig() throws IOException {
    Properties config = new Properties();
    try (InputStream in = DispatchApplication.class.getResourceAsStream("/dispatch.properties")) {
      config.load(in);
    }
    return config;
  }

  private static String setting(Properties config, String env, String property) {
    String value = System.getenv(env);
    return value != null ? value : config.getProperty(property);
  }
}
