Конвейер соберём в таком виде:

text
git push → Gitea (webhook)
              └→ n8n (оркестратор)
                   ├→ запуск Jenkins job (REST API)
                   │     └→ Jenkinsfile: checkout → build → sonar-scanner
                   │           → quality gate (webhook SonarQube → Jenkins)
                   ├→ Jenkins по завершении стучится обратно в n8n
                   ├→ n8n спрашивает статус quality gate у SonarQube (REST)
                   ├→ (опционально) Ollama пишет человекочитаемое резюме проблем
                   └→ Telegram: статус + ссылки на коммит, сборку, отчёт SonarQube
Внутри docker-сети сервисы общаются по именам (gitea, jenkins, sonarqube, n8n, ollama), наружу белые адреса нужны только для браузера и Telegram-вебхуков.

1. docker-compose.yml — добавляем gitea, n8n, ollama
yaml
services:
  gitea:
    image: gitea/gitea:latest
    container_name: gitea
    environment:
      - USER_UID=1000
      - USER_GID=1000
      - GITEA__database__DB_TYPE=postgres
      - GITEA__database__HOST=${POSTGRES_HOST}:${POSTGRES_PORT}
      - GITEA__database__NAME=${GITEA_DB_NAME}
      - GITEA__database__USER=${GITEA_DB_USER}
      - GITEA__database__PASSWD=${GITEA_DB_PASSWORD}
    ports:
      - "3000:3000"
      - "2222:22"
    volumes:
      - gitea_data:/data
    networks: [stack]
    restart: unless-stopped

  n8n:
    image: n8nio/n8n:latest
    container_name: n8n
    environment:
      - N8N_HOST=<белый-ip>
      - N8N_PORT=5678
      - WEBHOOK_URL=https://<белый-адрес>:5678/   # или http://<белый-ip>:5678/
      - GENERIC_TIMEZONE=Asia/Omsk
    ports:
      - "5678:5678"
    volumes:
      - n8n_data:/home/node/.n8n
    networks: [stack]
    restart: unless-stopped

  ollama:
    image: ollama/ollama:latest
    container_name: ollama
    ports:
      - "11434:11434"
    volumes:
      - ollama_data:/root/.ollama
    networks: [stack]
    restart: unless-stopped

volumes:
  gitea_data:
  n8n_data:
  ollama_data:
  jenkins_home:
  sonarqube_data:
  sonarqube_extensions:
  sonarqube_logs:
Строку version: "3.8" удалите — она устарела. Для Gitea пробросьте белый порт 3000, для n8n — 5678; Ollama наружу можно не давать, ей пользуются только изнутри сети.

2. Реквизиты — соберите всё до настройки
Что	Где взять	Кому передаём
Gitea PAT	Gitea → Settings → Applications, scopes: repository, webhook	Jenkins (git checkout)
Jenkins API Token	Jenkins → ваш юзер → Security → API Token	n8n
SonarQube token	SonarQube → My Account → Security → Generate Token (тип CI)	Jenkins
SonarQube server entry	Jenkins → System → SonarQube servers: name sonar, URL http://sonarqube:9000, Secret text с токеном	pipeline
Telegram bot token	@BotFather → /newbot	n8n
Chat ID	узнать через getUpdates после первого сообщения боту	n8n
Webhook secret	любая случайная строка	Gitea-вебхук и n8n
Пароли и токены храните в Credentials Jenkins и Credentials n8n — не в репозитории.

3. Jenkins: плагины, сервер, Jenkinsfile
В Jenkins установите плагины SonarQube Scanner (и Git уже есть). В Manage Jenkins → System → SonarQube servers: name sonar, URL http://sonarqube:9000. В Tools создайте установку сканера с авто-загрузкой, имя sonar-scanner. В Credentials добавьте Secret text sonar-token с токеном из SonarQube.

И в SonarQube добавьте вебхук на Jenkins: Administration → Configuration → Webhooks → http://jenkins:8080/sonarqube-webhook/ — без него waitForQualityGate будет висеть до таймаута.

Jenkinsfile (в репозитории проекта):

groovy
pipeline {
    agent any
    parameters {
        string(name: 'REPO_URL', defaultValue: '')
        string(name: 'BRANCH', defaultValue: 'main')
        string(name: 'COMMIT', defaultValue: '')
        string(name: 'N8N_CALLBACK_URL', defaultValue: '')
        string(name: 'RUN_ID', defaultValue: '')
    }
    environment {
        SONAR_TOKEN = credentials('sonar-token')
    }
    stages {
        stage('Checkout') {
            steps {
                git branch: params.BRANCH, url: params.REPO_URL
            }
        }
        stage('Build') {
            steps {
                sh 'echo "build your project here (mvn/gradle/npm/go build)"'
            }
        }
        stage('SonarQube Analysis') {
            steps {
                withSonarQubeEnv('sonar') {
                    sh """
                    sonar-scanner \
                      -Dsonar.projectKey=my-project \
                      -Dsonar.branch.name=${params.BRANCH} \
                      -Dsonar.token=${SONAR_TOKEN}
                    """
                }
            }
        }
        stage('Quality Gate') {
            steps {
                timeout(time: 10, unit: 'MINUTES') {
                    waitForQualityGate abortPipeline: true
                }
            }
        }
    }
    post {
        always {
            script {
                sh """
                curl -s -X POST '${params.N8N_CALLBACK_URL}' \
                     -H 'Content-Type: application/json' \
                     -d '{"runId":"${params.RUN_ID}","status":"${currentBuild.currentResult}","buildUrl":"${BUILD_URL}","commit":"${params.COMMIT}","branch":"${params.BRANCH}"}'
                """
            }
        }
    }
}
RUN_ID и N8N_CALLBACK_URL — связка, по которой n8n поймёт, о какой сборке идёт речь (если одновременно гоняется несколько джоб). Токен Gitea для приватного репозитория добавьте отдельным credential (git url: ..., credentialsId: 'gitea-pat').

4. Gitea: вебхук на n8n
В репозитории: Settings → Webhooks → Add Webhook → Gitea:

Target URL: http://<белый-ip>:5678/webhook/gitea-push (production URL из n8n)
Trigger: Push Events
Secret: та самая случайная строка
5. n8n: воркфлоу-оркестратор
Nodes по порядку:

Webhook — POST /gitea-push, в настройках включить проверку секрета (или проверить через Function node: X-Gitea-Signature HMAC-SHA256 от тела).
Set — извлечь ref → branch, after → commit, repository.clone_url → repo URL, сгенерировать runId (uuid).
HTTP Request — старт Jenkins-джобы:
POST http://jenkins:8080/job/quality-pipeline/buildWithParameters
Auth: Basic, user + API token
Body form: REPO_URL, BRANCH, COMMIT, RUN_ID, N8N_CALLBACK_URL=http://n8n:5678/webhook/jenkins-done
Ответ 201, в заголовке Location — URL queue item.
HTTP Request (цикл) — GET <location>/api/json?tree=executable[number,url], пока executable == null, с задержкой (Loop Over Items + Wait 2s).
Respond to Webhook — сразу ответить Gitea 200 OK, не держать его ждать.
Webhook /jenkins-done (второй триггер) — сюда стучится Jenkins из post-блока.
HTTP Request — статус качества: GET http://sonarqube:9000/api/qualitygates/project_status?projectKey=my-project&branch=<branch> (Basic auth: токен как username). Поле projectStatus.status → OK / ERROR.
Telegram (credentials: bot token + chat id) — сообщение вида:
text
✅ Pipeline my-project / main @ a1b2c3d

Quality Gate: PASSED
Build: SUCCESS (2 min 14 s)

🔗 Коммит: http://<белый-gitea>/<owner>/<repo>/commit/a1b2c3d
🔗 Сборка: http://<белый-jenkins>/job/quality-pipeline/42/
🔗 Отчёт: http://<белый-sonarqube>/dashboard?id=my-project
Для свежих проектов n8n «настроен» только после первого запуска: Webhook-ноды активируются при включении workflow (переключатель Active), production-URL появится после сохранения.

6. Ollama — резюме проблем по-человечески
Здесь он даёт наибольшую ценность: вместо сырого списка из 30 issues в Telegram — короткое резюме. После получения статуса quality gate:

HTTP Request — GET http://sonarqube:9000/api/issues/search?projectKeys=my-project&resolved=false&ps=50&s=SEVERITY — собрать топ-проблемы (severity, message, component).
Ollama Model (нода n8n, LangChain) — http://ollama:11434, модель например qwen2.5-coder:7b (вытяните командой docker exec ollama ollama pull qwen2.5-coder:7b). Промпт: «Сделай короткое резюме по проблемам качества кода для команды: сколько критичных, какие 3–5 самых важных, одна рекомендация. JSON вход: ...»
Telegram — второе сообщение с резюме перед списком ссылок.
Ollama держите только внутри сети — наружу белым адресом его выставлять незачем и небезопасно.

7. Порядок запуска
bash
docker compose up -d
Затем по очереди: инициализировать Gitea (мастер-установка на :3000, подключение к базе gitea — она уже готова), создать репозиторий и PAT; Jenkins — забрать initialAdminPassword, поставить плагины, добавить credentials и джобу quality-pipeline типа Pipeline (Jenkinsfile from SCM или в теле джобы); SonarQube — сгенерировать токен, добавить вебхук на Jenkins; n8n — зарегистрировать пользователя, собрать воркфлоу, включить Active; BotFather — токен, chat id.

Первый сквозной тест: маленький тестовый репозиторий в Gitea → push → смотрите, как по цепочке зажигаются ноды в n8n (Execution log) и приходит сообщение в Telegram.

Из подлых мест, где обычно спотыкаются: вебхук SonarQube → Jenkins (без него quality gate вечно ждёт), waitForQualityGate без передачи projectKey в sonar-scanner (имя проекта должно совпадать в API-запросе n8n), и NAT/файрвол между контейнерами и белыми адресами — изнутри сети ходите по именам, а не по внешним IP.
