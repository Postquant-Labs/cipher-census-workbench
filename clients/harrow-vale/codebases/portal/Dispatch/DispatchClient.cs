using System.Net.Http.Json;
using System.Security.Cryptography.X509Certificates;
using Microsoft.Extensions.Options;

namespace HarrowVale.Portal.Dispatch;

public sealed class DispatchOptions
{
    public required string BaseUrl { get; init; }
    public required ClientCertificateOptions ClientCertificate { get; init; }
}

public sealed class ClientCertificateOptions
{
    public required string Path { get; init; }
    public required string Password { get; init; }
}

public sealed record Consignment(string Reference, string Status, DateTimeOffset UpdatedAt);

/// <summary>
/// Calls dispatch's partner API, authenticating with the portal's client
/// certificate (mutual TLS).
/// </summary>
public sealed class DispatchClient
{
    private readonly HttpClient _http;

    public DispatchClient(IOptions<DispatchOptions> options)
    {
        var settings = options.Value;
        var handler = new HttpClientHandler();
        handler.ClientCertificates.Add(LoadClientCertificate(settings.ClientCertificate));
        _http = new HttpClient(handler) { BaseAddress = new Uri(settings.BaseUrl) };
    }

    private static X509Certificate2 LoadClientCertificate(ClientCertificateOptions certificate) =>
        new(certificate.Path, certificate.Password);

    public Task<Consignment?> GetConsignmentAsync(string reference) =>
        _http.GetFromJsonAsync<Consignment>($"consignments/{Uri.EscapeDataString(reference)}");
}
