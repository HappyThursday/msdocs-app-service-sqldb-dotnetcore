using Azure.Monitor.OpenTelemetry.AspNetCore;
using Microsoft.EntityFrameworkCore;
using DotNetCoreSqlDb.Data;

var builder = WebApplication.CreateBuilder(args);

// Preserve the original local-development connection name, and the Azure
// App Service connection-string name in production.
var connectionName = builder.Environment.IsDevelopment()
    ? "MyDbConnection"
    : "AZURE_SQL_CONNECTIONSTRING";
var connectionString = builder.Configuration.GetConnectionString(connectionName)
    ?? throw new InvalidOperationException($"Missing connection string: {connectionName}");

builder.Services.AddDbContext<MyDatabaseContext>(options =>
    options.UseSqlServer(connectionString, sql => sql.EnableRetryOnFailure(
        maxRetryCount: 5,
        maxRetryDelay: TimeSpan.FromSeconds(15),
        errorNumbersToAdd: new[] { 40613 })));

builder.Services.AddControllersWithViews();
builder.Logging.AddAzureWebAppDiagnostics();

// Use code-based instrumentation so the lab doesn't depend on App Service
// autoinstrumentation. Local development works without an Insights resource.
var insightsConnection = builder.Configuration["APPLICATIONINSIGHTS_CONNECTION_STRING"];
if (!string.IsNullOrWhiteSpace(insightsConnection))
{
    builder.Services.AddOpenTelemetry().UseAzureMonitor(options =>
    {
        options.ConnectionString = insightsConnection;
        // A low trace rate helps keep a small practice lab economical.
        options.TracesPerSecond = 1.0;
    });
}

var app = builder.Build();

// Create/update the existing ToDo schema using the repository's EF migrations.
// Only run in the explicitly configured Azure lab. No separate EF CLI or
// migrations bundle is required. Do not use this pattern for multi-instance production.
if (!app.Environment.IsDevelopment() &&
    app.Configuration.GetValue<bool>("AZ305_RUN_MIGRATIONS"))
{
    using var scope = app.Services.CreateScope();
    var db = scope.ServiceProvider.GetRequiredService<MyDatabaseContext>();
    app.Logger.LogInformation("AZ-305 lab: applying database migrations.");
    await db.Database.MigrateAsync();
    app.Logger.LogInformation("AZ-305 lab: database migrations complete.");
}

if (!app.Environment.IsDevelopment())
{
    app.UseExceptionHandler("/Home/Error");
    app.UseHsts();
}

app.UseHttpsRedirection();
app.UseStaticFiles();
app.UseRouting();
app.UseAuthorization();

// Process-level health check, deliberately not a database probe.
app.MapGet("/healthz", () => Results.Ok(new { status = "healthy" }));
app.MapControllerRoute(
    name: "default",
    pattern: "{controller=Todos}/{action=Index}/{id?}");

app.Run();
