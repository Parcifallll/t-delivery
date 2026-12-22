"""Оценка нагрузки T-Delivery. Вывод в Markdown, размеры в десятичных единицах."""

import argparse
from dataclasses import dataclass
from decimal import Decimal, ROUND_HALF_UP

DAY = 86_400
PEAK = 4
STOP_LIST = 50_000
GPS_PEAK = 50_000
SEARCHES = 15
STATUS = 8
PAYMENT_EVENTS = 2
ASSIGNMENTS = 1.1
REVIEWS = 0.2
REFUNDS = 0.02
OUTBOX = STATUS + PAYMENT_EVENTS
EVENTS = OUTBOX + ASSIGNMENTS + 1  # включая решение антифрода

# Операция, обращений на заказ, байт в платформу и из неё.
HTTP = [
    ("GET /search", SEARCHES, 500, 20_000),
    ("GET /restaurants", 5, 500, 5_000),
    ("GET /restaurants/{id}/menu", 3, 500, 30_000),
    ("POST /quotes", 2, 1_000, 2_000),
    ("POST /orders", 1, 2_000, 1_000),
    ("GET /orders/{id}", 2, 500, 3_000),
    ("POST /orders/{id}/kitchen", 3, 500, 500),
    ("POST /orders/{id}/delivery", 2, 500, 500),
    ("POST /orders/{id}/cancel", 0.05, 500, 500),
    ("POST /orders/{id}/substitutions", 0.1, 500, 500),
    ("POST /offers/{id}/reply", 2, 500, 500),
    ("GET /payments/{id}", 1, 500, 1_000),
    ("GET /me/orders", 0.5, 500, 5_000),
    ("POST /orders/{id}/review", REVIEWS, 1_000, 500),
]
PROVIDERS = [
    ("Платёжные операции", 2, 1_000, 1_500),
    ("Возвраты", REFUNDS, 1_000, 1_500),
    ("POST /webhooks/payments", 1, 1_500, 500),
    ("Карты", 3, 5_000, 500),
    ("Push/SMS", 5, 300, 1_000),
]
# Таблица, новых строк на заказ, байт на строку без индексов.
TABLES = [
    ("orders", 1, 1_500),
    ("order_items", 4, 400),
    ("order_status_history", STATUS, 200),
    ("assignments", ASSIGNMENTS, 400),
    ("payments", 1, 600),
    ("payment_operations", 2, 600),
    ("refunds", REFUNDS, 500),
    ("ledger_entries", 6, 200),
    ("payout_items", 2, 250),
    ("promo_redemptions", 0.3, 200),
    ("loyalty_entries", 1, 200),
    ("reviews", REVIEWS, 1_000),
]


def number(value):
    if isinstance(value, str):
        return value
    rounded = Decimal(str(value)).quantize(Decimal("0.0001"), rounding=ROUND_HALF_UP)
    return f"{rounded:,.4f}".rstrip("0").rstrip(".").replace(",", " ").replace(".", ",")


def row(name, *values):
    print("|", name, "|", " | ".join(map(number, values)), "|")


@dataclass(frozen=True)
class Traffic:
    """Пропускная способность в МБ/с со стороны платформы или CDN."""

    incoming: float = 0
    outgoing: float = 0
    peak_in: float = 0
    peak_out: float = 0

    def __add__(self, other):
        return Traffic(self.incoming + other.incoming, self.outgoing + other.outgoing,
                       self.peak_in + other.peak_in, self.peak_out + other.peak_out)

    @property
    def average(self):
        return self.incoming + self.outgoing

    @property
    def peak(self):
        return self.peak_in + self.peak_out


def traffic(name, flows, orders):
    print(f"\n### {name}\n")
    print("| Поток | Б вход | Б выход | Вызовов/с | Пик/с | Вход МБ/с | Выход МБ/с | Всего МБ/с | Пик МБ/с |")
    print("| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |")
    total = Traffic()
    total_rate = total_peak = 0
    for label, count, size_in, size_out, *fixed_peak in flows:
        rate = orders * count / DAY
        peak = fixed_peak[0] if fixed_peak else rate * PEAK
        flow = Traffic(rate * size_in / 1e6, rate * size_out / 1e6,
                       peak * size_in / 1e6, peak * size_out / 1e6)
        row(label, size_in, size_out, rate, peak, flow.incoming, flow.outgoing,
            flow.average, flow.peak)
        total += flow
        total_rate += rate
        total_peak += peak
    row("**Всего**", "—", "—", total_rate, total_peak, total.incoming,
        total.outgoing, total.average, total.peak)
    return total


def bandwidth(label, flow):
    row(label, flow.incoming, flow.outgoing, flow.average, flow.peak_in,
        flow.peak_out, flow.peak, flow.average * 8, flow.peak * 8)


def volumes(name, gb):
    row(name, gb, gb * 30 / 1000, gb * 365 / 1000)


def report(orders, online, interval, watch, images, gps_days):
    print(f"## {number(orders)} заказов в сутки, {number(online)} курьеров в среднем, GPS раз в {interval} с")
    print(f"\nПросмотр карты — {watch} мин/заказ, фото — {images} загрузок/заказ.")
    print("\n| Спрос, запросов/с | Среднее | Пик ×4 | Флешмоб ×100 |")
    print("| --- | ---: | ---: | ---: |")
    for label, per_order in [("Оформление", 1), ("Поиск", SEARCHES)]:
        rate = orders * per_order / DAY
        row(label, rate, rate * PEAK, rate * 100)
    other_calls = sum(count for _, count, _, _ in HTTP) - SEARCHES
    gateway = 10_000 + (orders * other_calls + STOP_LIST) / DAY * PEAK
    print(f"\nПри 10 000 RPS поиска и прочих операциях на ×4 шлюз получит {number(gateway)} RPS.")
    points = online * DAY / interval
    http = traffic("API приложений", HTTP + [
        ("PATCH /menu/{id}/availability", STOP_LIST / orders, 500, 500),
    ], orders)
    ws = traffic("WebSocket", [
        ("GPS от курьера", points / orders, 300, 0, GPS_PEAK / interval),
        ("Позиция и ETA клиенту", watch * 60 / interval, 0, 300),
        ("Предложение курьеру", 3, 0, 1_000),
        ("Статусы участникам", STATUS * 2, 0, 500),
    ], orders)
    cdn = traffic("CDN", [("Фото", images, 500, 50_000)], orders)
    providers = traffic("Внешние провайдеры", PROVIDERS, orders)
    print("\n### Сеть, МБ/с и Мбит/с\n")
    print("| Участок | Вход МБ/с | Выход МБ/с | Сумма МБ/с | Пик вход | Пик выход | Пик МБ/с | Мбит/с | Пик Мбит/с |")
    print("| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |")
    bandwidth("HTTP", http)
    bandwidth("WebSocket", ws)
    bandwidth("Приложения без CDN", http + ws)
    bandwidth("CDN", cdn)
    bandwidth("Приложения с CDN", http + ws + cdn)
    bandwidth("Провайдеры отдельно", providers)
    events = orders * EVENTS + STOP_LIST
    kafka = (events * 1_000 + points * 150) / DAY / 1e6
    kafka_peak = (events * PEAK / DAY * 1_000 + GPS_PEAK / interval * 150) / 1e6
    print(f"\nВход Kafka — {number(kafka)} МБ/с в среднем и {number(kafka_peak)} МБ/с в пик.")
    print("\n### Постоянные таблицы PostgreSQL\n")
    print("| Таблица | строк/заказ | Б/строка | млн строк/сут | ГБ/сут | ТБ/30 дней | ТБ/год |")
    print("| --- | ---: | ---: | ---: | ---: | ---: | ---: |")
    pg = 0
    for name, count, size in TABLES:
        gb = orders * count * size / 1e9
        pg += gb
        row(name, count, size, orders * count / 1e6, gb, gb * 30 / 1000, gb * 365 / 1000)
    rows = sum(count for _, count, _ in TABLES)
    print(f"\n{number(rows)} строк на заказ, {number(rows * orders * PEAK / DAY)} вставок/с в пик.")
    print("\n### Объёмы\n")
    print("| Поток | ГБ/сут | ТБ/30 дней | ТБ/год |")
    print("| --- | ---: | ---: | ---: |")
    gps = points * 64 / 1e9
    volumes("PostgreSQL, постоянные таблицы", pg)
    volumes("GPS в S3", gps)
    volumes("Первичные данные до удаления", pg + gps)
    volumes("Kafka, запись одной копии", kafka * DAY / 1000)
    volumes("ClickHouse, без GPS", events * 250 / 1e9)
    volumes("Временные таблицы PostgreSQL", orders * (OUTBOX * 1_000 + 2 * 150) / 1e9)
    print(f"\n### Остаток с нуля при сроке хранения GPS в сутках — {gps_days}\n")
    print("| Данные | ГБ за 1 день | ТБ за 30 дней | ТБ за 365 дней |")
    print("| --- | ---: | ---: | ---: |")
    def retained(days):
        return pg * days + gps * min(days, gps_days)

    row("Постоянные таблицы и GPS", retained(1), retained(30) / 1000, retained(365) / 1000)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--orders", type=int, default=3_000_000, help="заказов в сутки")
    parser.add_argument("--online", type=int, default=17_000, help="среднее число курьеров онлайн")
    parser.add_argument("--interval", type=int, choices=[3, 4, 5], default=4, help="секунд между точками")
    parser.add_argument("--watch", type=int, default=8, help="минут просмотра карты на заказ")
    parser.add_argument("--images", type=int, default=40, help="загрузок фото на заказ")
    parser.add_argument("--gps-days", type=int, default=30, help="срок хранения GPS в сутках")
    args = parser.parse_args()
    if args.orders <= 0 or not 0 <= args.online <= GPS_PEAK or min(args.watch, args.images, args.gps_days) < 0:
        parser.error("Нужно положительное число заказов, 0–50 000 курьеров и неотрицательные объёмы.")
    report(**vars(args))
