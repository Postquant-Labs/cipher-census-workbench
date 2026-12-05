using HarrowVale.Portal.Dispatch;
using HarrowVale.Portal.Sessions;

var builder = WebApplication.CreateBuilder(args);

builder.Services.Configure<DispatchOptions>(builder.Configuration.GetSection("Dispatch"));
builder.Services.AddSingleton<DispatchClient>();
builder.Services.AddSingleton<SessionKeyAgreement>();

var app = builder.Build();

app.MapPost("/session", (SessionKeyAgreement sessions, SessionHello hello) =>
    Results.Ok(sessions.Accept(hello)));

app.MapGet("/consignments/{reference}", async (DispatchClient dispatch, string reference) =>
    await dispatch.GetConsignmentAsync(reference) is { } consignment
        ? Results.Ok(consignment)
        : Results.NotFound());

app.Run();
