git clone git@github.com:HappyThursday/msdocs-app-service-sqldb-dotnetcore.git

cd msdocs-app-service-sqldb-dotnetcore

azd env new az305-lab

bash scripts/restore-azd-env.sh

azd deploy web -e az305-lab
