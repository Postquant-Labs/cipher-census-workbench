package com.harrowvale.dispatch.edi;

import java.nio.charset.StandardCharsets;

/** One X12 interchange (ISA ... IEA), as sent to or received from a partner. */
public record EdiMessage(String senderId, String receiverId, String transactionSet, String body) {
  public byte[] bytes() {
    return body.getBytes(StandardCharsets.US_ASCII);
  }
}
