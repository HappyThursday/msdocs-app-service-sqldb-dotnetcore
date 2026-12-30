param name string
param location string
param sqlLocation string
param resourceToken string

@secure()
param databasePassword string

var appName = '${name}-${resourceToken}'
var sqlAdmin = 'az305labadmin'

// SQL Free offer. Do not disable useFreeLimit or enable paid overages
// to work around a subscription or region eligibility error.
resource sqlServer 'Microsoft.Sql/servers@2023-08-01' = {
  name: '${appName}-server-${sqlLocation}'
  location: sqlLocation
  properties: {
    administratorLogin: sqlAdmin
    administratorLoginPassword: databasePassword
    version: '12.0'
    minimalTlsVersion: '1.2'
    publicNetworkAccess: 'Enabled'
  }
  // No 0.0.0.0 "allow Azure services" rule and no open Internet rule.
  // scripts/configure-sql-firewall.sh adds ONLY the web app's current outbound IPs.
  resource database 'databases@2023-08-01' = {
    name: '${name}-database'
    location: sqlLocation
    sku: {
      name: 'GP_S_Gen5'
      tier: 'GeneralPurpose'
      family: 'Gen5'
      capacity: 2
    }
    properties: {
      createMode: 'Default'
      useFreeLimit: true
      freeLimitExhaustionBehavior: 'AutoPause'
      maxSizeBytes: 34359738368
      requestedBackupStorageRedundancy: 'Local'
      minCapacity: json('0.5')
      autoPauseDelay: 60
    }
  }
}

// Shared Linux compute (not Basic B1). No virtual network integration.
resource appPlan 'Microsoft.Web/serverfarms@2022-09-01' = {
  name: '${appName}-plan'
  location: location
  kind: 'linux'
  sku: {
    name: 'F1'
    tier: 'Free'
  }
  properties: {
    reserved: true
  }
}

// The cap is a safeguard, not an exact spending limit.
// ARM accepts a decimal quota; json() represents the decimal in Bicep.
resource workspace 'Microsoft.OperationalInsights/workspaces@2023-09-01' = {
  name: '${appName}-workspace'
  location: location
  properties: {
    sku: {
      name: 'PerGB2018'
    }
    retentionInDays: 30
    workspaceCapping: {
      dailyQuotaGb: json('0.1')
    }
  }
}

resource insights 'Microsoft.Insights/components@2020-02-02' = {
  name: '${appName}-insights'
  location: location
  kind: 'web'
  properties: {
    Application_Type: 'web'
    WorkspaceResourceId: workspace.id
    IngestionMode: 'LogAnalytics'
  }
}

// Lab-only SQL authentication: credentials are passed as a secure ARM
// parameter and stored in the App Service connection-string settings.
// No credential is emitted in deployment outputs.
var sqlConnection = 'Server=tcp:${sqlServer.name}.database.windows.net,1433;Initial Catalog=${sqlServer::database.name};User ID=${sqlAdmin};Password=${databasePassword};Encrypt=True;TrustServerCertificate=False;Connection Timeout=60;Pooling=False;'

resource web 'Microsoft.Web/sites@2022-09-01' = {
  name: appName
  location: location
  kind: 'app,linux'
  tags: {
    'azd-service-name': 'web'
    'azd-env-name': name
  }
  properties: {
    serverFarmId: appPlan.id
    httpsOnly: true
    siteConfig: {
      linuxFxVersion: 'DOTNETCORE|10.0'
      alwaysOn: false
      minTlsVersion: '1.2'
      ftpsState: 'Disabled'
      appCommandLine: 'dotnet DotNetCoreSqlDb.dll'
      appSettings: [
        {
          name: 'APPLICATIONINSIGHTS_CONNECTION_STRING'
          value: insights.properties.ConnectionString
        }
        {
          name: 'AZ305_RUN_MIGRATIONS'
          value: 'true'
        }
        {
          name: 'ASPNETCORE_ENVIRONMENT'
          value: 'Production'
        }
        {
          name: 'OTEL_SERVICE_NAME'
          value: 'az305-todo'
        }
      ]
      connectionStrings: [
        {
          name: 'AZURE_SQL_CONNECTIONSTRING'
          type: 'SQLAzure'
          connectionString: sqlConnection
        }
      ]
    }
  }
  resource ftp 'basicPublishingCredentialsPolicies@2023-12-01' = {
    name: 'ftp'
    properties: {
      allow: false
    }
  }
  resource scm 'basicPublishingCredentialsPolicies@2023-12-01' = {
    name: 'scm'
    properties: {
      allow: false
    }
  }
  resource logs 'config@2022-09-01' = {
    name: 'logs'
    properties: {
      applicationLogs: {
        fileSystem: {
          level: 'Information'
        }
      }
    }
  }
  // Ensure the database exists before AZD returns the provisioned web app.
  dependsOn: [
    sqlServer::database
  ]
}

output AZURE_WEB_APP_NAME string = web.name
output AZURE_SQL_SERVER_NAME string = sqlServer.name
output AZURE_SQL_DATABASE_NAME string = sqlServer::database.name
output AZURE_LOG_ANALYTICS_NAME string = workspace.name
output AZURE_APPLICATION_INSIGHTS_NAME string = insights.name
output WEB_URI string = 'https://${web.properties.defaultHostName}'
output WEB_APP_LOG_STREAM string = 'https://portal.azure.com/#@/resource${web.id}/logStream'
