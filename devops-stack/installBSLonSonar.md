docker exec -u root -it 95cb59d78dd1 bash
cd /opt/sonarqube/extensions/plugins
curl -fLO https://github.com/1c-syntax/sonar-bsl-plugin-community/releases/download/v1.20.0/sonar-communitybsl-plugin-1.20.0.jar
exit
docker restart 95cb59d78dd1

sonar-scanner-ce \
  -Dsonar.projectKey=ut_ec \
  -Dsonar.sources=. \
  -Dsonar.host.url=https://sonarq.dev1c.tech \
  -Dsonar.token=sqp_b766e9b26679a2539d82581d848551248cb99377
  
sonar.sources=./
sonar.sourceEncoding=UTF-8
sonar.inclusions=**/*.bsl,**/*.os,**/*.xml
sonar.exclusions=**/Reports/**/,**/Reports/Регламентирован*/**/*.*
sonar.lang.patterns.xml=**/*.xsd,**/*.xsl
sonar.bsl.languageserver.skipSupport=with support locked


Понял, объясняю с нуля, максимально просто.

Главное, что нужно знать: секрет вы придумываете сами. Это не то, что надо где-то получить — это просто произвольная парольная строка, которую вы пишете в двух местах: в Jenkinsfile и в URL вебхука в Gitea. Секреты должны совпадать — это и есть защита, чтобы посторонние не могли запускать ваши сборки.

Шаг 1. Придумайте секрет
Например, строка из букв и цифр. Возьмём условно:

text
gitea-push-secret-2026
Придумайте свою, можно любой набор символов.

Шаг 2. Добавьте триггер в Jenkinsfile
В декларативном пайплайне добавьте блок triggers — на уровне pipeline, рядом с parameters (не внутрь stages). Вставьте и замените секрет на свой:

groovy
pipeline {
    agent any
    parameters {
        // ... ваши параметры остаются как есть
    }
    triggers {
        GenericTrigger(
            genericVariables: [
                [key: 'BRANCH', value: '$.ref', expression: 'refs/heads/(.*)'],
                [key: 'COMMIT', value: '$.after']
            ],
            token: 'gitea-push-secret-2026',
            causeString: 'Push from Gitea on $BRANCH',
            printContributedVariables: true,
            silentResponse: false
        )
    }
    stages {
        // ... ваши stages без изменений
    }
}
Не забудьте: перед этим плагин Generic Webhook Trigger должен быть установлен — Manage Jenkins → Plugins → Available plugins → найдите в поиске → Install.

Шаг 3. Запустите джобу один раз вручную
Нажмите Build Now на вашей джобе. Это нужно, чтобы Jenkins прочитал новый Jenkinsfile и зарегистрировал триггер. Без этого вебхук будет отвечать ошибкой.

Шаг 4. Создайте вебхук в Gitea
Откройте ваш репозиторий в Gitea (gitc.dev1c.tech/bessome/tasker).
Справа вверху или в меню репозитория: Settings (Настройки) → Webhooks (Вебхуки).
Нажмите Add Webhook → Gitea.
Заполните:
Поле	Что вписать
Target URL	http://<адрес-jenkins>:8080/generic-webhook-trigger/invoke?token=gitea-push-secret-2026
Method	POST
Trigger On: Custom Events	выберите Push Events (или снимите все галки, кроме Push)
Active	включено
В Target URL подставьте реальный адрес вашего Jenkins — тот, по которому Gitea может до него достучаться. Токен в URL должен совпадать с тем, что вы написали в token: в Jenkinsfile.

Нажмите Add Webhook для сохранения.
Шаг 5. Разрешите Gitea стучаться в Jenkins
Если Jenkins у вас на внутреннем адресе (судя по логам — да, 192.168.6.x), Gitea по умолчанию заблокирует отправку вебхуков на приватные адреса. Это чинится в конфиге Gitea:

Найдите файл /data/gitea/conf/app.ini (если Gitea в докере — файл обычно внутри тома, проверить можно так: docker exec -it gitea cat /data/gitea/conf/app.ini).
Добавьте или дополните секцию:
ini
[webhook]
ALLOWED_HOST_LIST = 192.168.6.*
Перезапустите Gitea: docker restart gitea.
Вместо правки файла можно задать переменную окружения при запуске контейнера: GITEA__webhook__ALLOWED_HOST_LIST=192.168.6.*.

Шаг 6. Проверка
В Gitea напротив созданного вебхука нажмите Test Delivery — должен отправиться тестовый POST.
В Jenkins на странице сборки должно появиться новое событие.
Затем сделайте настоящий коммит в master и запушьте — сборка стартует автоматически, в истории появится причина «Push from Gitea on master».
Если что-то не взлетело
Откройте в Gitea: Settings → Webhooks → ваш вебхук — там видна история доставок с кодами ответов:

403 — секрет в URL не совпал с token: в Jenkinsfile, либо триггер ещё не активирован (вернитесь к шагу 3);
404 — не установлен плагин Generic Webhook Trigger;
таймаут или connection refused — Jenkins недоступен с Gitea по сети или не сработало ALLOWED_HOST_LIST.
Пройдите по шагам и на проблемном напишите мне, что получилось — разберём дальше 🙂


