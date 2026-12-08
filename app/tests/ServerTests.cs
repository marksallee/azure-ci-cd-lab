using System.Net;
using System.Text.Json;
using Microsoft.AspNetCore.Mvc.Testing;

public class ServerTests : IClassFixture<WebApplicationFactory<Program>>
{
    private readonly HttpClient _client;

    public ServerTests(WebApplicationFactory<Program> factory)
    {
        Environment.SetEnvironmentVariable("APP_ENV", "test");
        Environment.SetEnvironmentVariable("APP_VERSION", "abc123");
        Environment.SetEnvironmentVariable("APP_PLATFORM", "unit-test");
        _client = factory.CreateClient();
    }

    [Fact]
    public async Task Healthz_returns_ok()
    {
        var response = await _client.GetAsync("/healthz");
        Assert.Equal(HttpStatusCode.OK, response.StatusCode);
        using var json = JsonDocument.Parse(await response.Content.ReadAsStringAsync());
        Assert.Equal("ok", json.RootElement.GetProperty("status").GetString());
    }

    [Theory]
    [InlineData("/version")]
    [InlineData("/")]
    public async Task Version_reports_build_and_environment(string path)
    {
        var response = await _client.GetAsync(path);
        Assert.Equal(HttpStatusCode.OK, response.StatusCode);
        using var json = JsonDocument.Parse(await response.Content.ReadAsStringAsync());
        Assert.Equal("abc123", json.RootElement.GetProperty("version").GetString());
        Assert.Equal("test", json.RootElement.GetProperty("environment").GetString());
        Assert.Equal("unit-test", json.RootElement.GetProperty("platform").GetString());
    }

    [Fact]
    public async Task Unknown_path_is_404()
    {
        var response = await _client.GetAsync("/nope");
        Assert.Equal(HttpStatusCode.NotFound, response.StatusCode);
    }
}
