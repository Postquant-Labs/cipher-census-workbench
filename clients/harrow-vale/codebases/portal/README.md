# Harrow & Vale customer portal

The customer portal for Harrow & Vale Logistics: customers sign in, book
collections and track their consignments. The portal books through dispatch's
partner API, which it calls with a client certificate (mutual TLS).

Customer sessions are encrypted end to end between the portal and the
tracking widget, with a key agreed per session (`Sessions/SessionKeyAgreement.cs`).

```sh
dotnet run --project Portal.csproj
```

Configuration is in `appsettings.json`; `Dispatch:BaseUrl` is dispatch's
partner API.
