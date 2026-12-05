# Harrow & Vale dispatch

The dispatch service for Harrow & Vale Logistics: it books collections and
deliveries, and exchanges EDI messages (X12 204 load tenders, 214 shipment
status, 990 responses) with trading partners over AS2. Every outbound message
is signed with Harrow & Vale's EDI key, and every inbound one is verified with
the partner's certificate.

```sh
mvn package
DISPATCH_EDI_KEY=/etc/harrowvale/edi-signing.pem \
DISPATCH_PARTNERS=/etc/harrowvale/partners \
  java -jar target/dispatch-4.2.0.jar
```

The EDI key is an RSA key in PEM, read with Bouncy Castle. Partner
certificates are PEM files named after the partner's EDI interchange ID.
