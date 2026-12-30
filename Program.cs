using Azure.Monitor.OpenTelemetry.AspNetCore;
using Microsoft.EntityFrameworkCore;
using DotNetCoreSqlDb.Data;

var builder = WebApplication.CreateBuilder(args);

// Select the database backend.
var useInMemory = builder.Configuration
    .GetValue<bool>("AZ305_USE_INMEMORY");

if (useInMemory)
{
    builder.Services.AddDbContext<MyDatabaseContext>(
        options => options.UseInMemoryDatabase("AZ305Lab"));
}
else
{
    var connectionName = builder.Environment.IsDevelopment()
        ? "MyDbConnection"
        : "AZURE_SQL_CONNECTIONSTRING";

    var connectionString = builder.Configuration
        .GetConnectionString(connectionName)
        ?? throw new InvalidOperationException(
            $"Missing connection string: {connectionName}");

    builder.Services.AddDbContext<MyDatabaseContext>(
        options => options.UseSqlServer(
            connectionString,
            sql => sql.EnableRetryOnFailure(
                maxRetryCount: 5,
                maxRetryDelay: TimeSpan.FromSeconds(15),
                errorNumbersToAdd: new[] { 40613 })));
}

builder.Services.AddControllersWithViews();
builder.Logging.AddAzureWebAppDiagnostics();

// Configure Application Insights.
var insightsConnection = builder.Configuration[
    "APPLICATIONINSIGHTS_CONNECTION_STRING"];

if (!string.IsNullOrWhiteSpace(insightsConnection))
{
    builder.Services.AddOpenTelemetry().UseAzureMonitor(options =>
    {
        options.ConnectionString = insightsConnection;
        options.TracesPerSecond = 1.0;
    });
}

// Build the application.
var app = builder.Build();

// Initialize the selected database.
if (useInMemory)
{
    using var scope = app.Services.CreateScope();

    var db = scope.ServiceProvider
        .GetRequiredService<MyDatabaseContext>();

    await db.Database.EnsureCreatedAsync();

    app.Logger.LogInformation(
        "AZ-305 lab: In-memory database initialized.");
}
else if (!app.Environment.IsDevelopment() &&
         app.Configuration.GetValue<bool>("AZ305_RUN_MIGRATIONS"))
{
    using var scope = app.Services.CreateScope();

    var db = scope.ServiceProvider
        .GetRequiredService<MyDatabaseContext>();

    app.Logger.LogInformation(
        "AZ-305 lab: applying SQL database migrations.");

    await db.Database.MigrateAsync();

    app.Logger.LogInformation(
        "AZ-305 lab: SQL database migrations complete.");
}

// Configure the HTTP pipeline.
if (!app.Environment.IsDevelopment())
{
    app.UseExceptionHandler("/Home/Error");
    app.UseHsts();
}

app.UseHttpsRedirection();
app.UseStaticFiles();
app.UseRouting();
app.UseAuthorization();

// Health check independent of Azure SQL.
app.MapGet("/healthz", () => Results.Ok(new
{
    status = "healthy",
    database = useInMemory ? "InMemory" : "AzureSQL"
}));

app.MapControllerRoute(
    name: "default",
    pattern: "{controller=Todos}/{action=Index}/{id?}");

app.Run();
