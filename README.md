# n8n-docker-ci-gitea-sonarqube-jenkins
# CI для доработок 1С для покрытия тестами и оценки качества кода

# Соберу всё в один рабочий стек: три контейнера в общей сети, вебхук от Gitea на Jenkins, сканирование в пайплайне и quality gate обратно в Jenkins. Проверил актуальные детали по документации SonarSource и свежим гайдам.

# В каталоге ./devops-stack укажите адрес, логин, пароль для postgressql 
```
cd ./devops-stack
chmod +x ./prepare-postgres.sh <br>
./prepare-postgres.sh <br>
```

# Проверить файл docker-compose.yml и далее запустить сборку: 

```
docker compose --env-file .env up -d
```

