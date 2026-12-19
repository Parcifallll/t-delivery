workspace "T-Delivery" "Контекст и архитектура платформы доставки" {
    !impliedRelationships false

    model {
        customer = person "Клиент" "Выбирает блюда, оплачивает заказ и следит за доставкой."
        restaurant = person "Сотрудник ресторана" "Обновляет меню, подтверждает заказы и время готовности."
        courier = person "Курьер" "Забирает заказ и вручает его клиенту."
        ops = person "Operations Manager" "Контролирует операционную деятельность доставки в своём городе"
        analyst = person "Fraud Analyst" "Разбирает спорные отказы, подтверждает или снимает блокировку и фиксирует причину."

        banks = softwareSystem "Платежные провайдеры" "Проводят платежи, возвраты и выплаты партнёрам." "External"
        maps = softwareSystem "Сервис карт" "Строит маршруты и оценивает время в пути." "External"
        alerts = softwareSystem "Сервисы SMS и push" "Доставляют уведомления и коды подтверждения." "External"
        identity = softwareSystem "Сервис внешней авторизации" "Позволяет войти через стороннюю учётную запись." "External"

        td = softwareSystem "T-Delivery" "Принимает заказы, организует оплату, назначает курьера и отслеживает доставку." "Platform" {

            // Клиенты
            customerApp = container "Customer App" "Каталог, заказ, оплата, трекинг, отзывы" "Mobile" "Client"
            restaurantApp = container "Restaurant App" "Заказы, меню, стоп-лист, статистика" "Mobile / Tablet" "Client"
            courierApp = container "Courier App" "Заказы, навигация, подтверждения, заработок" "Mobile" "Client"
            opsDash = container "City Dashboards" "Метрики и алерты по городам" "Grafana" "Client"

            // Вход
            cdn = container "CDN" "Статика и фото меню" "CDN" "Edge"
            apiGw = container "API Gateway" "Авторизация, лимиты, маршрутизация" "Envoy / Kong" "Edge"

            // Сервисы
            catalog = container "Catalog & Search" "Меню, стоп-лист, поиск, рекомендации" "Python/Django, сервис" "Service"
            order = container "Order Service" "Жизненный цикл заказа, отмена, идемпотентность, расчёт цены и наценки, промокоды, рефералы, кэшбек" "Python/Django, сервис" "Service" {
                orderApi = component "Order API" "Команды и запросы заказа: создать, получить, отменить, подтвердить забор и вручение. Слой идемпотентности" "gRPC / REST" "Component"
                checkout = component "Checkout Orchestrator" "Сценарий оформления: проверки, расчёт, резерв оплаты, сохранение заказа" "Python/Django" "Component"
                pricing = component "Pricing Calculator" "Корзина, доставка, динамическая наценка, чаевые, валюта, срок действия расчёта" "Python/Django" "Component"
                promo = component "Promo & Loyalty Engine" "Промокоды, рефералы, кэшбек-баллы, совместимость и лимиты" "Python/Django" "Component"
                stateMachine = component "Order State Machine" "Этапы заказа, правила переходов с версией, отмена, частичное выполнение и замена" "Python/Django" "Component"
                scheduler = component "Deadline Scheduler" "Таймеры: ответ ресторана, согласие на замену, срок резерва. Воркер опрашивает таблицу дедлайнов" "Python/Django" "Component"
                consumers = component "Event Consumers" "Читают события оплат, назначений, позиции и ETA, стоп-листа" "Kafka consumer" "Component"
                outbox = component "Outbox Publisher" "Публикует события заказа из таблицы исходящих событий" "Python/Django" "Component"
                repo = component "Order Repository" "Доступ к схемам orders и core: заказы, дедлайны, outbox, промо и баллы" "Django ORM" "Component"
                clients = component "Dependency Clients" "Клиенты Catalog, Antifraud, Payments с таймаутами и обработкой ошибок" "gRPC" "Component"
            }
            payments = container "Payments Service" "Резерв, списание, M-Pesa, наличные, возвраты, выплаты, леджер" "Python/Django, сервис" "Service" {
                paymentsApi = component "Payments API" "Вход для Order и приложений: резерв оплаты, способы и статус оплаты. Слой идемпотентности" "gRPC / REST" "Component"
                orchestrator = component "Payment Orchestrator" "Сценарии оплаты: резерв, списание, снятие резерва" "Python/Django" "Component"
                adapters = component "Provider Adapters" "Адаптеры провайдеров: карты Visa/MC/МИР, СБП, Apple/Google Pay, наличные" "Python/Django" "Component"
                webhooks = component "Webhook Handler" "Проверка подписи, суммы и валюты, дедупликация уведомлений провайдеров" "Python/Django" "Component"
                refunds = component "Refund Manager" "Полные и частичные возвраты" "Python/Django" "Component"
                ledger = component "Ledger" "Журнал проводок: оплаты, возвраты, комиссии, чаевые" "Python/Django" "Component"
                payouts = component "Payout & Cash Settlement" "Выплаты ресторанам и курьерам, долг по наличным" "Python/Django" "Component"
                recon = component "Reconciliation" "Сверка с провайдерами при неизвестном исходе операции" "Python/Django" "Component"
                payConsumers = component "Event Consumers" "События заказа: подтверждение, отмена, вручение" "Kafka consumer" "Component"
                payOutbox = component "Outbox Publisher" "Публикует события оплат и возвратов из таблицы исходящих событий" "Python/Django" "Component"
                regionRouter = component "Region Router & Repository" "По рынку заказа выбирает региональную БД. Персональные данные остаются в своей стране" "Django ORM" "Component"
            }
            matching = container "Matching & Tracking" "Подбор курьера, batch 2-3 заказа, переназначение, приём GPS, ETA. Включает модуль WebSocket Gateway: GPS курьеров и позиция курьера клиенту" "Go, сервис" "Service" {
                wsGateway = component "WebSocket Gateway" "Соединения курьеров (GPS на вход, предложения на выход) и клиентов (позиция и ETA курьера). Авторизация, heartbeat, переподключение" "WebSocket" "Component"
                locationIngest = component "Location Ingest" "Проверка точек (время, номер), отбрасывает дубли и опоздавшие, сохраняет текущую позицию" "Go" "Component"
                courierRegistry = component "Courier Registry" "Онлайн-статус, загрузка, транспорт, рейтинг, лимит наличных" "Go" "Component"
                candidateSelector = component "Candidate Selector" "Геопоиск кандидатов вокруг ресторана: расстояние, загрузка, транспорт, зона, свежесть координат" "Go" "Component"
                assignmentEngine = component "Assignment Engine" "Ранжирование кандидатов, сборка маршрута из 2-3 заказов (забор раньше вручения)" "Go" "Component"
                offerManager = component "Offer Manager" "Предложения курьерам в памяти сервиса, таймауты, один победитель при двух согласиях, переназначение" "Go" "Component"
                etaCalculator = component "ETA Calculator" "Пересчёт ETA по событиям (назначение, смена остановки, отклонение) и по редкому таймеру" "Go" "Component"
                mapsClient = component "Maps Client" "Запросы маршрутов и времени у провайдера карт, кэш маршрутов" "Go" "Component"
                trackingSubs = component "Tracking Subscriptions" "Право видеть позицию: клиент только на время своей доставки" "Go" "Component"
                trackArchiver = component "Track Archiver" "Пакетная выгрузка GPS-треков в холодное хранилище" "Go" "Component"
                mtConsumers = component "Event Consumers" "События заказа: готов к подбору, отмена, связь заказ-курьер" "Kafka consumer" "Component"
                mtPublisher = component "Event Publisher" "События назначения, позиции, ETA и поток GPS" "Kafka producer" "Component"
            }
            notifications = container "Notifications Service" "Push, SMS, чат" "Python/Django, сервис" "Service"
            auth = container "Auth & Profiles" "SMS OTP, OAuth, профили, отзывы, история" "Python/Django, модуль" "Module"
            antifraud = container "Antifraud" "Проверка заказов, промокодов, отзывов" "Python/Django, модуль" "Module"
            analytics = container "Analytics & Reporting" "Статистика ресторана, заработок курьера, метрики городов" "Python/Django, модуль" "Module"

            // Шина
            kafka = container "Event Bus" "События заказа, оплат, назначений, GPS" "Kafka" "Bus"

            // Хранилища
            ordersDb = container "Orders DB" "Заказы, статусы, назначения. Шарды по региону" "PostgreSQL" "Database"
            paymentsDb = container "Payments DB" "Операции, возвраты, выплаты, леджер. PCI-контур" "PostgreSQL" "Database"
            payDbRu = container "Payments DB · Россия" "Платежи и леджер рынков РФ. Несколько кластеров в РФ. Персональные данные не покидают страну" "PostgreSQL" "Database"
            payDbKz = container "Payments DB · Казахстан" "Платежи и леджер рынков Казахстана. Кластер в Казахстане. Персональные данные не покидают страну" "PostgreSQL" "Database"
            payDbAe = container "Payments DB · ОАЭ (Дубай)" "Платежи и леджер рынков ОАЭ. Кластер в Дубае. Персональные данные не покидают страну" "PostgreSQL" "Database"
            coreDb = container "Core DB" "Пользователи, меню, промо, баллы" "PostgreSQL" "Database"
            redis = container "Cache & Realtime Store" "Позиции курьеров, кэш, ключи идемпотентности, лимиты" "Redis" "Database"
            searchIdx = container "Search Index" "Индекс ресторанов и блюд" "OpenSearch" "Database"
            objectStore = container "Object Storage" "Фото меню, холодные GPS-треки, архив" "S3-совместимое" "Database"
            olap = container "Analytics Store" "Метрики, отчёты, история событий" "ClickHouse" "Database"
        }

        // C1
        customer -> td "Оформляет и отслеживает заказ"
        restaurant -> td "Подтверждает заказ и обновляет меню"
        courier -> td "Принимает доставку, передаёт координаты и статус"
        ops -> td "Контролирует операционную деятельность доставки"
        analyst -> td "Проверяет спорные отказы и фиксирует решения"
        td -> banks "Запрашивает оплату или возврат"
        td -> maps "Запрашивает маршруты и время в пути"
        td -> alerts "Передаёт сообщения для доставки"
        td -> identity "Запрашивает подтверждение входа"

        // ---------- C2: люди -> клиенты ----------
        customer -> customerApp "Использует"
        restaurant -> restaurantApp "Использует"
        courier -> courierApp "Использует"
        ops -> opsDash "Смотрит"

        // ---------- C2: клиенты -> вход ----------
        customerApp -> cdn "Фото меню" "HTTPS"
        customerApp -> apiGw "Каталог, заказ, оплата" "HTTPS"
        restaurantApp -> apiGw "Заказы, меню, стоп-лист" "HTTPS"
        courierApp -> apiGw "Заказы, подтверждения" "HTTPS"
        customerApp -> matching "Позиция курьера на карте" "WSS"
        courierApp -> matching "GPS каждые 3-5 с, предложения" "WSS"
        opsDash -> olap "Запросы метрик" "SQL"
        cdn -> objectStore "Читает фото" "S3 API"

        // ---------- C2: вход -> сервисы ----------
        apiGw -> auth "Проверка токена" "gRPC"
        apiGw -> catalog "Поиск, меню" "gRPC / REST"
        apiGw -> order "Заказы" "gRPC / REST"
        apiGw -> payments "Оплата" "gRPC / REST"
        apiGw -> analytics "Отчёты" "gRPC / REST"

        // ---------- C2: связи сервисов между собой ----------
        order -> antifraud "Проверка до оплаты и права на скидку" "gRPC"
        order -> payments "Резерв оплаты" "gRPC"
        order -> catalog "Проверка наличия и цены" "gRPC"
        order -> matching "Запрос подбора курьера" "event"
        matching -> order "Назначение, позиция и ETA для статуса" "event"
        matching -> maps "Маршруты, ETA" "HTTPS"
        catalog -> order "Стоп-лист, снимок меню" "event"
        auth -> identity "OAuth" "OAuth 2.0"
        auth -> notifications "Отправка OTP" "gRPC"
        payments -> banks "Платежи, возвраты, выплаты" "HTTPS"
        banks -> payments "Webhooks результата" "HTTPS"
        notifications -> alerts "Push, SMS" "HTTPS"
        antifraud -> auth "Данные профиля" "gRPC"

        // ---------- C2: сервисы -> Kafka ----------
        order -> kafka "Публикует и читает события заказа" "Kafka"
        payments -> kafka "События оплат и возвратов" "Kafka"
        matching -> kafka "События назначений, поток GPS и ETA" "Kafka"
        catalog -> kafka "Изменения меню и стоп-листа" "Kafka"
        notifications -> kafka "Читает события для уведомлений" "Kafka"
        analytics -> kafka "Читает все события" "Kafka"
        antifraud -> kafka "Читает события, публикует решения" "Kafka"

        // ---------- C2: сервисы -> хранилища ----------
        order -> ordersDb "Читает и пишет" "SQL"
        order -> coreDb "Промо, баллы, рефералы" "SQL"
        order -> redis "Ключи идемпотентности" "Redis"
        payments -> paymentsDb "Читает и пишет" "SQL"
        payments -> redis "Дедупликация вебхуков" "Redis"
        auth -> coreDb "Профили, отзывы" "SQL"
        catalog -> coreDb "Меню, цены, стоп-лист" "SQL"
        catalog -> searchIdx "Индексирует и ищет" "HTTPS"
        catalog -> redis "Кэш меню" "Redis"
        catalog -> objectStore "Фото меню" "S3 API"
        matching -> redis "Текущие позиции и загрузка курьеров" "Redis"
        matching -> objectStore "Архив треков" "S3 API"
        antifraud -> redis "Счётчики и лимиты" "Redis"
        apiGw -> redis "Лимиты запросов" "Redis"
        analytics -> olap "Агрегаты и отчёты" "SQL"

        // ---------- C3: Order Service ----------
        apiGw -> orderApi "Команды и запросы заказа" "gRPC / REST"
        orderApi -> redis "Ключи идемпотентности" "Redis"
        orderApi -> checkout "Оформление заказа"
        orderApi -> stateMachine "Отмена, забор, вручение"
        orderApi -> repo "Чтение заказа и истории"
        checkout -> pricing "Расчёт итога"
        checkout -> promo "Резерв промо и баллов"
        checkout -> clients "Проверки и резерв оплаты"
        checkout -> stateMachine "Создание заказа"
        checkout -> repo "Сохранение заказа"
        pricing -> promo "Расчёт скидки"
        promo -> repo "Промо, баллы, рефералы"
        clients -> catalog "Наличие и цена" "gRPC"
        clients -> antifraud "Риск до оплаты и право на скидку" "gRPC"
        clients -> payments "Резерв оплаты" "gRPC"
        stateMachine -> repo "Сохранение этапа с версией"
        stateMachine -> outbox "Событие о переходе"
        stateMachine -> promo "Возврат промо и баллов при отмене"
        stateMachine -> scheduler "Постановка дедлайна"
        scheduler -> stateMachine "Истечение срока"
        scheduler -> repo "Таблица дедлайнов"
        kafka -> consumers "События оплат, назначений, позиции и ETA, стоп-листа" "Kafka"
        consumers -> stateMachine "Применение события"
        outbox -> repo "Чтение исходящих событий"
        outbox -> kafka "События заказа" "Kafka"
        repo -> ordersDb "Заказы, статусы, дедлайны, outbox" "SQL"
        repo -> coreDb "Промо и баллы" "SQL"

        // ---------- C3: Payments Service ----------
        order -> paymentsApi "Резерв оплаты" "gRPC"
        apiGw -> paymentsApi "Способы и статус оплаты" "HTTPS"
        paymentsApi -> orchestrator "Резерв, списание, снятие резерва"
        paymentsApi -> redis "Ключи идемпотентности" "Redis"
        orchestrator -> adapters "Запрос к провайдеру"
        orchestrator -> ledger "Проводки"
        orchestrator -> regionRouter "Сохранение операции"
        orchestrator -> payOutbox "Событие об оплате"
        adapters -> banks "Платежи, возвраты, выплаты" "HTTPS"
        banks -> webhooks "Результат платежа" "HTTPS"
        webhooks -> orchestrator "Применение результата"
        webhooks -> redis "Дедупликация уведомлений" "Redis"
        payConsumers -> orchestrator "Подтверждение заказа: списание"
        payConsumers -> refunds "Отмена заказа: возврат"
        payConsumers -> payouts "Вручение: выплата"
        refunds -> adapters "Возврат у провайдера"
        refunds -> ledger "Проводки возврата"
        refunds -> regionRouter "Сохранение возврата"
        refunds -> payOutbox "Событие о возврате"
        payouts -> adapters "Выплата партнёру"
        payouts -> ledger "Проводки выплат"
        payouts -> regionRouter "Сохранение выплат"
        recon -> adapters "Запрос статуса операции"
        recon -> orchestrator "Исправление статуса"
        recon -> regionRouter "Выборка незавершённых операций"
        ledger -> regionRouter "Запись проводок"
        payOutbox -> regionRouter "Чтение исходящих событий"
        payOutbox -> kafka "События оплат и возвратов" "Kafka"
        kafka -> payConsumers "События заказа" "Kafka"
        regionRouter -> payDbRu "Рынки РФ" "SQL"
        regionRouter -> payDbKz "Рынки Казахстана" "SQL"
        regionRouter -> payDbAe "Рынки ОАЭ" "SQL"

        // ---------- C3: Matching & Tracking ----------
        courierApp -> wsGateway "GPS каждые 3-5 с, предложения" "WSS"
        customerApp -> wsGateway "Позиция и ETA курьера" "WSS"
        apiGw -> offerManager "Принять или отклонить предложение" "gRPC / REST"
        wsGateway -> locationIngest "Точки GPS"
        wsGateway -> trackingSubs "Проверка права, подписка"
        trackingSubs -> wsGateway "Позиция и ETA клиенту"
        offerManager -> wsGateway "Предложение курьеру"
        locationIngest -> redis "Текущие позиции" "Redis"
        locationIngest -> trackingSubs "Новая позиция"
        locationIngest -> etaCalculator "Новая позиция"
        locationIngest -> mtPublisher "Поток GPS"
        courierRegistry -> redis "Онлайн, загрузка, позиции" "Redis"
        candidateSelector -> courierRegistry "Поиск курьеров в радиусе"
        assignmentEngine -> candidateSelector "Кандидаты по фильтрам"
        assignmentEngine -> mapsClient "Время пути до ресторана"
        assignmentEngine -> offerManager "Лучший кандидат или маршрут"
        offerManager -> etaCalculator "Первый расчёт ETA при назначении"
        offerManager -> mtPublisher "Курьер назначен"
        etaCalculator -> mapsClient "Пересчёт маршрута"
        etaCalculator -> trackingSubs "Обновлённый ETA"
        etaCalculator -> mtPublisher "ETA"
        mapsClient -> maps "Маршруты и время" "HTTPS"
        trackArchiver -> objectStore "Архив треков" "S3 API"
        kafka -> trackArchiver "Поток GPS" "Kafka"
        kafka -> mtConsumers "События заказа" "Kafka"
        mtConsumers -> assignmentEngine "Заказ готов к подбору"
        mtConsumers -> offerManager "Отмена: закрыть предложения"
        mtConsumers -> trackingSubs "Связь заказ-курьер"
        mtPublisher -> kafka "Назначение, позиция, ETA, поток GPS" "Kafka"
    }

    views {
        systemContext td "C1" {
            title "C1 | Контекст T-Delivery"
            include *
            autoLayout tb 380 160
        }

        container td "C2" "C2: контейнеры T-Delivery. Сверху клиенты, снизу хранилища" {
            include *
            exclude banks maps alerts identity customer restaurant courier ops analyst payDbRu payDbKz payDbAe
            autoLayout tb 200 120
        }

        component order "C3" "C3: компоненты Order Service" {
            include *
            autoLayout tb 200 120
        }

        component payments "C3-Payments" "C3: компоненты Payments Service. Сервис работает в РФ, в регионах только БД" {
            include *
            autoLayout tb 200 120
        }

        component matching "C3-Matching" "C3: компоненты Matching & Tracking" {
            include *
            autoLayout tb 200 120
        }

        styles {
            element "Person" {
                shape Person
                background #08427b
                color #ffffff
            }
            element "External" {
                shape RoundedBox
                background #8a8a8a
                color #ffffff
            }
            element "Platform" {
                background #1168bd
                color #ffffff
            }
            element "Client" {
                shape RoundedBox
                background #2e7d32
                color #ffffff
            }
            element "Edge" {
                background #00838f
                color #ffffff
            }
            element "Service" {
                background #1168bd
                color #ffffff
            }
            element "Module" {
                background #5c8dd6
                color #ffffff
            }
            element "Component" {
                background #4a86d8
                color #ffffff
            }
            element "Bus" {
                shape Pipe
                background #ef6c00
                color #ffffff
            }
            element "Database" {
                shape Cylinder
                background #6a1b9a
                color #ffffff
            }
        }
    }
}
