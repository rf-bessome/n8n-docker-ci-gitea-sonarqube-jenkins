# При настройке TOOLS - SonarQube scanner из Maven может не вытягивать
# Ставим сами в докер. Подготовка:

```
docker ps 
```
# Находим id Docker контейнера janson, у меня это 
# 		3a460d98df22

# Шаг 1. Установка внутри контейнера
# с хоста — unzip обычно нет в базовом образе, ставим его от root
docker exec -u root -it 3a460d98df22 bash -c "apt-get update && apt-get install -y unzip curl"

# Затем внутри контейнера (от пользователя jenkins, у него есть права на /var/jenkins_home):
```
docker exec -it 3a460d98df22 bash
mkdir -p /var/jenkins_home/tools/scanner && cd /var/jenkins_home/tools/scanner
curl -fLO https://repo1.maven.org/maven2/org/sonarsource/scanner/cli/sonar-scanner-cli/8.1.0.6389/sonar-scanner-cli-8.1.0.6389-linux-x64.zip
unzip sonar-scanner-cli-8.1.0.6389-linux-x64.zip
rm sonar-scanner-cli-8.1.0.6389-linux-x64.zip

```

# Проверка:
```
/var/jenkins_home/tools/scanner/sonar-scanner-8.1.0.6389-linux-x64/bin/sonar-scanner --version
```
# Вывод у меня: 
```
03:53:28.488 INFO  Scanner configuration file: /var/jenkins_home/tools/scanner/sonar-scanner-8.1.0.6389-linux-x64/conf/sonar-scanner.properties
03:53:28.491 INFO  Project root configuration file: NONE
03:53:28.509 INFO  SonarScanner CLI 8.1.0.6389
03:53:28.517 INFO  Linux 6.8.4-3-pve amd64
```

# Шаг 2. Настройка Tools
# Manage Jenkins → Tools → SonarQube Scanner → installation sonar-scanner-ce:

# снимите галку Install automatically (иначе снова пойдёт на CloudFront);
# в Installation directory укажите: /var/jenkins_home/tools/scanner/sonar-scanner-8.1.0.6389-linux-x64 
# сохраните.
# Теперь tool 'sonar-scanner-ce' в пайплайне вернёт реальный путь, а ${scannerHome}/bin/sonar-scanner найдётся.

