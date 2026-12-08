/// <summary>
/// Where this service is running (APP_ENV / APP_PLATFORM) and which build it is
/// (APP_VERSION = git SHA), so a smoke test can prove that the SAME image is
/// running in dev, staging and prod.
/// </summary>
public record BuildInfo(string App, string Environment, string Platform, string Version, string Host)
{
    public static BuildInfo Current() => new(
        "azure-ci-cd-lab",
        Read("APP_ENV", "local"),
        Read("APP_PLATFORM", "unknown"),
        Read("APP_VERSION", "dev"),
        System.Net.Dns.GetHostName());

    private static string Read(string name, string fallback) =>
        System.Environment.GetEnvironmentVariable(name) ?? fallback;
}
