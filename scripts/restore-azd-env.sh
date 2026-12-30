az account set \
  --subscription 91abf392-dce5-460f-89a1-843e3499ae22

azd env select az305-lab

azd env set AZURE_SUBSCRIPTION_ID \
  91abf392-dce5-460f-89a1-843e3499ae22

azd env set AZURE_LOCATION australiacentral

azd env set AZURE_SQL_LOCATION australiaeast

azd env set AZURE_RESOURCE_GROUP az305-lab_group

azd env set AZURE_WEB_APP_NAME az305-lab-rkqkuijjsuqug

azd env set AZURE_SQL_SERVER_NAME \
  az305-lab-rkqkuijjsuqug-server-australiaeast

azd env set AZURE_SQL_DATABASE_NAME az305-lab-database

azd env set AZURE_APPLICATION_INSIGHTS_NAME \
  az305-lab-rkqkuijjsuqug-insights

azd env set AZURE_LOG_ANALYTICS_NAME \
  az305-lab-rkqkuijjsuqug-workspace
