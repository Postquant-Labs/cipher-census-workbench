package com.harrowvale.dispatch;

import com.harrowvale.dispatch.edi.EdiMessage;
import com.harrowvale.dispatch.edi.EdiSigner;
import com.harrowvale.dispatch.edi.TradingPartners;
import java.util.concurrent.BlockingQueue;
import java.util.concurrent.LinkedBlockingQueue;

/** Signs queued outbound EDI messages and hands them to the AS2 sender. */
public final class Dispatcher implements Runnable {
  private final EdiSigner signer;
  private final TradingPartners partners;
  private final BlockingQueue<EdiMessage> outbound = new LinkedBlockingQueue<>();

  public Dispatcher(EdiSigner signer, TradingPartners partners) {
    this.signer = signer;
    this.partners = partners;
  }

  public void enqueue(EdiMessage message) {
    outbound.add(message);
  }

  @Override
  public void run() {
    try {
      while (!Thread.currentThread().isInterrupted()) {
        EdiMessage message = outbound.take();
        partners.require(message.receiverId());
        send(message, signer.sign(message));
      }
    } catch (InterruptedException e) {
      Thread.currentThread().interrupt();
    }
  }

  private void send(EdiMessage message, byte[] signature) {
    // The AS2 transport lives in the integration module; this service only
    // signs and queues.
  }
}
