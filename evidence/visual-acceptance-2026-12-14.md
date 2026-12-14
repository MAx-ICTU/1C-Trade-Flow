# Финальная визуальная приёмка — 14.12.2026

Принято для конфигурации 0.1.0.0 на обычной платформе 8.3.27.2342. Осмотр выполнен в отдельной базе, восстановленной **именно из поставляемого TradeFlow-demo.dt**, после полного прогона 583/583. SHA-256 DT: `F61EC22D8D91C962CAFAE5E2C26D29F894087901C08DE2E467D9EFFEE0E4BCFF`.

В режиме Предприятия открыты все 14 управляемых форм документов, все 7 карточек справочников и рабочее место. Проверены читаемость полей, табличных частей, сумм и оснований, переходы через разделы, штатная печать заказа и формирование отчёта остатков. В отчёте основного товара показаны 16 шт. и 1920 руб.; прочие демонстрационные товары учитываются отдельно. В Конфигураторе открыты все 10 основных схем СКД, список пяти ролей и права ОператорПродаж. Функциональные ограничения ролей дополнительно подтверждены 67 автоматическими проверками пяти реальных входов полного прогона.

Возврат на основании реализации и ввод начальных остатков открывались как незаписанные черновики и закрывались без сохранения. Денежные итоги нового документа вычисляются сервером при записи; просмотр незаписанного черновика не является проведением операции. Остальные формы открывались по существующим вымышленным демонстрационным записям. При визуальном осмотре документы не записывались и не перепроводились; конфигурация не изменялась.

Из этой же восстановленной базы экспортированы 10 печатных примеров MXL (27 страниц: в том числе 120 строк на 18 страницах) и 12 результатов настоящих СКД (12 страниц: 10 отчётов и два дополнительных листа). Все **39 страниц** отрендерены и просмотрены, включая полные страницы счетов-фактур, начало/конец длинного примера и нормативные книги. Итоги, шапки, подписи и колонтитулы читаемы, цифры не разбиты и не заменены ###, горизонтального разрезания таблиц нет. Файлы PDF и изображения страниц входят в каталог выпуска `printed-forms/` и `reports/`. Программные проверки экспорта: 16/16 для печати и 72/72 для отчётов.

После окончания осмотра повторно выполнены `ПроверитьДемо` — **10/10** и `ПроверитьОтчетыИПечать` — **138/138**, без ошибок. Протоколы: `post-ui-demo-2026-12-14.json` и `post-ui-reports-2026-12-14.json`. Обратная нативная XML-проверка ранее дала **189/189**; повторная полная сборка из отдельного Git-архива — **583/583**. Исходники приложения после этих прогонов не изменялись.

## Снимки интерфейса

Сохранён только снимок целевого окна 1С. Список снимков не подменяет программные проверки финансовых инвариантов.

- [01-workplace](visual/01-workplace.jpg)
- [02-order](visual/02-order.jpg)
- [03-order-print](visual/03-order-print.jpg)
- [04-warehouses](visual/04-warehouses.jpg)
- [05-inventory-report](visual/05-inventory-report.jpg)
- [06-skd-inventory](visual/06-skd-inventory.jpg)
- [07-skd-reserves](visual/07-skd-reserves.jpg)
- [08-skd-sales](visual/08-skd-sales.jpg)
- [09-skd-settlements](visual/09-skd-settlements.jpg)
- [10-skd-trial-balance](visual/10-skd-trial-balance.jpg)
- [11-skd-account-card](visual/11-skd-account-card.jpg)
- [12-skd-purchase-book](visual/12-skd-purchase-book.jpg)
- [13-skd-sales-book](visual/13-skd-sales-book.jpg)
- [14-skd-vat](visual/14-skd-vat.jpg)
- [15-skd-profit-tax](visual/15-skd-profit-tax.jpg)
- [16-config-roles](visual/16-config-roles.jpg)
- [17-sales-role](visual/17-sales-role.jpg)
- [18-sale](visual/18-sale.jpg)
- [19-return-draft](visual/19-return-draft.jpg)
- [20-corrective-invoice](visual/20-corrective-invoice.jpg)
- [21-advance-invoice](visual/21-advance-invoice.jpg)
- [22-issued-invoice](visual/22-issued-invoice.jpg)
- [23-received-invoice](visual/23-received-invoice.jpg)
- [24-period-close](visual/24-period-close.jpg)
- [25-money-receipt](visual/25-money-receipt.jpg)
- [26-money-payment](visual/26-money-payment.jpg)
- [27-reserve-cancellation](visual/27-reserve-cancellation.jpg)
- [28-opening-balances-draft](visual/28-opening-balances-draft.jpg)
- [29-stock-transfer](visual/29-stock-transfer.jpg)
- [30-stock-receipt](visual/30-stock-receipt.jpg)
- [31-warehouse-card](visual/31-warehouse-card.jpg)
- [32-item-card](visual/32-item-card.jpg)
- [33-unit-card](visual/33-unit-card.jpg)
- [34-organization-card](visual/34-organization-card.jpg)
- [35-counterparty-card](visual/35-counterparty-card.jpg)
- [36-contract-card](visual/36-contract-card.jpg)
- [37-bank-account-card](visual/37-bank-account-card.jpg)
