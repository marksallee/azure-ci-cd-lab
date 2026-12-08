// Tiny HTTP service used as the deployable for the CI/CD lab.
// /healthz  -> liveness     /  and /version -> which build is running where
var port = Environment.GetEnvironmentVariable("PORT") ?? "8080";

var builder = WebApplication.CreateBuilder(args);
builder.WebHost.UseUrls($"http://0.0.0.0:{port}");
var app = builder.Build();

app.MapGet("/healthz", () => Results.Ok(new { status = "ok" }));
app.MapGet("/", () => Results.Json(BuildInfo.Current()));
app.MapGet("/version", () => Results.Json(BuildInfo.Current()));
app.MapFallback(() => Results.Json(new { error = "not found" }, statusCode: 404));

Console.WriteLine($"listening on :{port} {BuildInfo.Current()}");
app.Run();

public partial class Program { }   // lets the tests start the app in memory
