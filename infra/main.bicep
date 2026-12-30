targetScope = 'subscription'

@minLength(1)
@maxLength(40)
@description('AZD environment name (use az305-lab).')
param name string

@minLength(1)
@description('Azure region selected in the AZD environment.')
param location string

@secure()
@description('Lab-only SQL server password, supplied from AZURE_SQL_ADMIN_PASSWORD.')
param databasePassword string

param sqlLocation string = location

var resourceToken = toLower(uniqueString(subscription().id, name, location))

resource resourceGroup 'Microsoft.Resources/resourceGroups@2021-04-01' = {
  name: '${name}_group'
  location: location
  tags: {
    'azd-env-name': name
    purpose: 'az305-lab'
  }
}

module resources 'resources.bicep' = {
  name: 'resources'
  scope: resourceGroup
  params: {
    name: name
    location: location
    resourceToken: resourceToken
    databasePassword: databasePassword
    sqlLocation: sqlLocation
  }
}

output AZURE_LOCATION string = location
output AZURE_RESOURCE_GROUP string = resourceGroup.name
output AZURE_WEB_APP_NAME string = resources.outputs.AZURE_WEB_APP_NAME
output AZURE_SQL_SERVER_NAME string = resources.outputs.AZURE_SQL_SERVER_NAME
output AZURE_SQL_DATABASE_NAME string = resources.outputs.AZURE_SQL_DATABASE_NAME
output AZURE_LOG_ANALYTICS_NAME string = resources.outputs.AZURE_LOG_ANALYTICS_NAME
output AZURE_APPLICATION_INSIGHTS_NAME string = resources.outputs.AZURE_APPLICATION_INSIGHTS_NAME
output WEB_URI string = resources.outputs.WEB_URI
output WEB_APP_LOG_STREAM string = resources.outputs.WEB_APP_LOG_STREAM
