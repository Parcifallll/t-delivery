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

        td = softwareSystem "T-Delivery" "Принимает заказы, организует оплату, назначает курьера и отслеживает доставку." "Platform"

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
    }

    views {
        systemContext td "C1" {
            title "C1 | Контекст T-Delivery"
            include *
            autoLayout tb 380 160
        }

        styles {
            element "Element" {
                color #14315e
                background #f0f5fd
                stroke #6a8bbf
            }

            element "Person" {
                shape Person
                background #f7f7f7
                color #1a1a1a
                stroke #757575
            }

            element "External" {
                shape RoundedBox
                background #fff6b6
                color #574900
                stroke #cbb333
            }

            element "Platform" {
                background #a0c4fb
                color #14315e
            }
        }
    }
}