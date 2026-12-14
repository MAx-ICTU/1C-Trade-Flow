"""Write declarative inputs for cc-1c-skills; never generate platform XML here."""
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
DEFINITIONS = ROOT / 'definitions'
DEFINITIONS.mkdir(exist_ok=True)
objects = []

def add(kind, name, **properties):
    obj = dict(type=kind, name=name, **properties)
    objects.append(obj)
    folder = DEFINITIONS / {'Catalog': 'catalogs', 'Document': 'documents', 'Report': 'reports',
                           'Enum': 'enums'}.get(kind, kind)
    folder.mkdir(exist_ok=True)
    (folder / (name + '.json')).write_text(json.dumps(obj, ensure_ascii=False, indent=2) + '\n', encoding='utf-8')

docnames = ['ВводНачальныхОстатков', 'ПоступлениеТоваров', 'ЗаказПокупателя', 'ОтменаРезерва',
            'ПеремещениеТоваров', 'РеализацияТоваров', 'ВозвратПокупателя', 'ПоступлениеДенег',
            'СписаниеДенег', 'СчетФактураПолученный', 'СчетФактураВыданный',
            'СчетФактураАвансовый', 'СчетФактураКорректировочный', 'ЗакрытиеПериода']
anydoc = ' + '.join('DocumentRef.' + n for n in docnames)
add('DefinedType', 'УчетныйДокумент', valueType=anydoc)
ref = 'DefinedType.УчетныйДокумент'

catalogs = {
    'Организации': ['ИНН: String(12)', 'КПП: String(9)', 'ПолноеНаименование: String(200)', 'Адрес: String(300)',
                    'Руководитель: String(100)', 'ГлавныйБухгалтер: String(100)', 'Телефон: String(30)'],
    'Склады': ['Организация: CatalogRef.Организации | req', 'Адрес: String(300)', 'Ответственный: String(100)'],
    'ЕдиницыИзмерения': ['КодОКЕИ: String(3)'],
    'Номенклатура': ['ЕдиницаИзмерения: CatalogRef.ЕдиницыИзмерения | req', 'Артикул: String(30)'],
    'Контрагенты': ['ИНН: String(12)', 'КПП: String(9)', 'ПолноеНаименование: String(200)', 'Адрес: String(300)',
                     'Поставщик: Boolean', 'Покупатель: Boolean'],
    'Договоры': ['Организация: CatalogRef.Организации | req', 'Контрагент: CatalogRef.Контрагенты | req', 'НомерДоговора: String(40)', 'ДатаДоговора: Date'],
    'БанковскиеСчета': ['Организация: CatalogRef.Организации', 'Контрагент: CatalogRef.Контрагенты',
                       'НомерСчета: String(20)', 'БИК: String(9)', 'Банк: String(150)', 'КорреспондентскийСчет: String(20)']}
for name, attrs in catalogs.items():
    add('Catalog', name, descriptionLength=150, codeLength=12, checkUnique=True, attributes=attrs)

for name, values in {
    'ВидыОперацийДенег': ['ОплатаПокупателя', 'ОплатаПоставщику', 'ВозвратПокупателю'],
    'ВидыСчетовФактур': ['Полученный', 'Выданный', 'Авансовый', 'Корректировочный'],
    'ВидыНалоговыхСобытий': ['Входной', 'Продажа', 'АвансПолученный', 'ЗачетАванса', 'Возврат', 'ВозвратАванса'],
    'ВидыНачальныхОстатков': ['Товары', 'ДолгПокупателя', 'ДолгПоставщику', 'Деньги', 'Баланс']}.items():
    add('Enum', name, values=values)

add('ChartOfCharacteristicTypes', 'ВидыСубконто', valueType='CatalogRef.Номенклатура + CatalogRef.Склады + CatalogRef.Контрагенты + CatalogRef.Договоры + CatalogRef.БанковскиеСчета + String(30) + ' + anydoc,
    predefined=['Номенклатура: CatalogRef.Номенклатура', 'Склады: CatalogRef.Склады', 'Контрагенты: CatalogRef.Контрагенты',
                'Договоры: CatalogRef.Договоры', 'ДокументыРасчетов: ' + anydoc,
                'БанковскиеСчета: CatalogRef.БанковскиеСчета', 'ДокументыПоступления: DocumentRef.ПоступлениеТоваров',
                'ДокументыВозврата: DocumentRef.ВозвратПокупателя', 'СчетаФактуры: ' + anydoc,
                'НалоговыеСобытия: String(30)', 'Бюджеты: String(30)', 'ВидыПродаж: String(30)', 'ВидыРезультата: String(30)'])
accounts = [('000','Вспомогательный','ActivePassive'),('41.01','Товары','Active'),('19.03','ВходнойНДС','Active'),
            ('19.09','НДСВозвратов','Active'),('51','РасчетныйСчет','Active'),('60.01','РасчетыСПоставщиками','ActivePassive'),
            ('60.02','АвансыПоставщикам','Active'),('62.01','РасчетыСПокупателями','ActivePassive'),('62.02','АвансыПокупателей','Passive'),
            ('68.02','РасчетыПоНДС','ActivePassive'),('68.04','НалогНаПрибыль','ActivePassive'),('68.04.1','НалогФедеральный','ActivePassive'),
            ('68.04.2','НалогРегиональный','ActivePassive'),('76.АВ','НДСАвансов','Active'),('90.01','Выручка','Passive'),
            ('90.02','Себестоимость','Active'),('90.03','НДСПродаж','Active'),('90.09','РезультатПродаж','ActivePassive'),('99','ПрибылиИУбытки','ActivePassive'),
            ('80','УставныйКапитал','Passive'),('84','НераспределеннаяПрибыль','ActivePassive')]
predefined = []
for code, name, kind in accounts:
    item = dict(name=name, code=code, description=name, accountType=kind)
    if code == '41.01': item.update(flags=['Количественный'], subconto=['Номенклатура', 'Склады'])
    elif code.startswith(('60.', '62.')) or code == '76.АВ': item['subconto'] = ['Контрагенты', 'Договоры', 'ДокументыРасчетов']
    elif code == '51': item['subconto'] = ['БанковскиеСчета']
    elif code == '19.03': item['subconto'] = ['Контрагенты', 'ДокументыПоступления', 'СчетаФактуры | Turnover']
    elif code == '19.09': item['subconto'] = ['Контрагенты', 'ДокументыВозврата', 'СчетаФактуры | Turnover']
    elif code == '68.02': item['subconto'] = ['НалоговыеСобытия']
    elif code.startswith('68.04.'): item['subconto'] = ['Бюджеты']
    elif code.startswith('90.'): item['subconto'] = ['ВидыПродаж']
    elif code == '99': item['subconto'] = ['ВидыРезультата']
    predefined.append(item)
bycode = {item['code']: item for item in predefined}
grouped = set()
parents = []
for code, name, children in [
    ('19','НДСПоприобретеннымЦенностям',['19.03','19.09']),
    ('41','ТоварыСводно',['41.01']),('60','ПоставщикиСводно',['60.01','60.02']),
    ('62','ПокупателиСводно',['62.01','62.02']),('76','ПрочиеРасчеты',['76.АВ']),
    ('90','ПродажиСводно',['90.01','90.02','90.03','90.09'])]:
    parents.append(dict(name=name,code=code,description=name,accountType='ActivePassive',childItems=[bycode[c] for c in children]))
    grouped.update(children)
bycode['68.04']['childItems']=[bycode['68.04.1'],bycode['68.04.2']]
parents.append(dict(name='НалогиСводно',code='68',description='Налоги и сборы',accountType='ActivePassive',childItems=[bycode['68.02'],bycode['68.04']]))
grouped.update(['68.02','68.04','68.04.1','68.04.2'])
predefined=[item for item in predefined if item['code'] not in grouped]+parents
add('ChartOfAccounts', 'Хозрасчетный', codeLength=8, descriptionLength=100, extDimensionTypes='ChartOfCharacteristicTypes.ВидыСубконто',
    maxExtDimensionCount=3, accountingFlags=['Количественный'], predefined=predefined)
add('AccountingRegister', 'Хозрасчетный', chartOfAccounts='ChartOfAccounts.Хозрасчетный', correspondence=True,
    dimensions=[dict(name='Организация', type='CatalogRef.Организации', balance=True)],
    resources=[dict(name='Сумма', type='Number(18,2)', balance=True),
               dict(name='Количество', type='Number(18,3)', balance=False, accountingFlag='ChartOfAccounts.Хозрасчетный.AccountingFlag.Количественный')])

org = ['Организация: CatalogRef.Организации']
goods = org + ['Склад: CatalogRef.Склады', 'Номенклатура: CatalogRef.Номенклатура']
settle = org + ['Контрагент: CatalogRef.Контрагенты', 'Договор: CatalogRef.Договоры']
registers = {
    'ТоварыНаСкладах': (goods, ['Количество: Number(18,3)', 'Стоимость: Number(18,2)'], 'Balance'),
    'Резервы': (goods + ['Заказ: DocumentRef.ЗаказПокупателя', 'СтрокаЗаказа: String(36)'], ['Количество: Number(18,3)'], 'Balance'),
    'ИсполнениеЗаказов': (['Заказ: DocumentRef.ЗаказПокупателя', 'СтрокаЗаказа: String(36)', 'ВидСобытия: String(30)'],
                         ['КоличествоЗаказано: Number(18,3)', 'КоличествоОтгружено: Number(18,3)', 'КоличествоОтменено: Number(18,3)'], 'Turnovers'),
    'Продажи': (goods + ['Контрагент: CatalogRef.Контрагенты', 'Договор: CatalogRef.Договоры', 'Заказ: DocumentRef.ЗаказПокупателя',
                       'Реализация: DocumentRef.РеализацияТоваров', 'СтрокаРеализации: String(36)'],
                ['Количество: Number(18,3)', 'ВыручкаБезНДС: Number(18,2)', 'НДС: Number(18,2)', 'Себестоимость: Number(18,2)'], 'Turnovers'),
    'Возвраты': (['Реализация: DocumentRef.РеализацияТоваров', 'СтрокаРеализации: String(36)'],
                 ['Количество: Number(18,3)', 'Себестоимость: Number(18,2)', 'СуммаБезНДС: Number(18,2)', 'НДС: Number(18,2)'], 'Turnovers'),
    'Расчеты': (settle + ['ОснованиеРасчетов: ' + ref, 'ВидРасчетов: String(30)'], ['Сумма: Number(18,2)'], 'Balance'),
    'ДенежныеСредства': (org + ['БанковскийСчет: CatalogRef.БанковскиеСчета'], ['Сумма: Number(18,2)'], 'Balance'),
    'НДС': (org + ['ВидСобытия: String(30)', 'Основание: ' + ref, 'СчетФактура: ' + ref, 'ИдентификаторСобытия: String(150)', 'Ставка: Number(5,2)'],
            ['База: Number(18,2)', 'НДС: Number(18,2)'], 'Turnovers'),
    'НалоговыйУчет': (org + ['ВидДоходаРасхода: String(30)', 'Основание: ' + ref], ['Доход: Number(18,2)', 'Расход: Number(18,2)', 'Налог: Number(18,2)'], 'Turnovers'),
    'РаспределениеОплат': (settle + ['Платеж: ' + ref, 'ОснованиеРасчетов: ' + ref],
                          ['Сумма: Number(18,2)', 'СуммаАванса: Number(18,2)', 'НДСАванса: Number(18,2)'], 'Balance')}
for name, (dimensions, resources, kind) in registers.items():
    attributes = ['НалоговыйПериод: Date', 'ДополнительныйЛист: Boolean', 'НомерДополнительногоЛиста: Number(6,0)'] if name == 'НДС' else []
    add('AccumulationRegister', name, dimensions=dimensions, resources=resources, attributes=attributes, registerType=kind)

info = {
    'СтавкиНалогов': (['ВидНалога: String(30)'], ['Ставка: Number(5,2)'], 'Day'),
    'ЖурналОпераций': (org + ['Документ: ' + ref], ['ДатаОперации: DateTime', 'Порядок: Number(15,0)', 'Предшественник: ' + ref], 'Nonperiodical'),
    'ЗависимостиДокументов': (['Предшественник: ' + ref, 'Зависимый: ' + ref], [], 'Nonperiodical'),
    'ЗакрытыеПериоды': (org + ['Месяц: Date'], ['ДатаГраницы: DateTime', 'ДокументЗакрытия: DocumentRef.ЗакрытиеПериода'], 'Nonperiodical'),
    'ДемоКлючи': (['Набор: String(40)', 'Ключ: String(100)'], ['СсылкаОбъекта: ' + ref + ' + ' + ' + '.join('CatalogRef.' + n for n in catalogs)], 'Nonperiodical')}
for name, (dimensions, resources, period) in info.items():
    add('InformationRegister', name, dimensions=dimensions, resources=resources, periodicity=period)

common = ['Организация: CatalogRef.Организации | req', 'Контрагент: CatalogRef.Контрагенты', 'Договор: CatalogRef.Договоры',
          'Склад: CatalogRef.Склады', 'СкладПолучатель: CatalogRef.Склады', 'Основание: ' + ref, 'БанковскийСчет: CatalogRef.БанковскиеСчета',
          'ВидОперации: EnumRef.ВидыОперацийДенег', 'Сумма: Number(18,2)', 'СуммаБезНДС: Number(18,2)', 'НДС: Number(18,2)',
          'СуммаСНДС: Number(18,2)', 'УсловияВычетаВыполнены: Boolean', 'НомерВходящегоДокумента: String(40)',
          'ДатаВходящегоДокумента: Date', 'МесяцЗакрытия: Date', 'Комментарий: String(300)']
goodscols = ['ИдентификаторСтроки: String(36)', 'Номенклатура: CatalogRef.Номенклатура', 'Количество: Number(15,3)',
             'ЦенаБезНДС: Number(15,4)', 'СкидкаПроцент: Number(5,2)', 'СтавкаНДС: Number(5,2)',
             'СуммаБезНДС: Number(18,2)', 'НДС: Number(18,2)', 'СуммаСНДС: Number(18,2)', 'Себестоимость: Number(18,2)',
             'СтрокаОснования: String(36)']
records = ['AccumulationRegister.' + n for n in registers] + ['AccountingRegister.Хозрасчетный']
seller_invoices = {'СчетФактураВыданный','СчетФактураАвансовый','СчетФактураКорректировочный'}
add('DocumentNumerator','СчетаФактурыПродаж',numberType='String',numberLength=11,numberPeriodicity='Year',checkUnique=True)
for name in docnames:
    sections = {}
    if name not in ['ПоступлениеДенег', 'СписаниеДенег', 'ЗакрытиеПериода']:
        sections['Товары'] = goodscols
    if name in ['ПоступлениеДенег', 'СписаниеДенег']:
        sections['Распределение'] = ['ОснованиеРасчетов: ' + ref, 'ВидРаспределения: String(30)', 'Сумма: Number(18,2)', 'СуммаАванса: Number(18,2)', 'НДСАванса: Number(18,2)']
    if name == 'ВводНачальныхОстатков':
        sections['Остатки'] = ['ВидОстатка: EnumRef.ВидыНачальныхОстатков', 'Контрагент: CatalogRef.Контрагенты', 'Договор: CatalogRef.Договоры',
                              'Счет: ChartOfAccountsRef.Хозрасчетный', 'Сумма: Number(18,2)', 'Дебет: Boolean']
    based = {'РеализацияТоваров':['Document.ЗаказПокупателя'], 'ОтменаРезерва':['Document.ЗаказПокупателя'],
             'ВозвратПокупателя':['Document.РеализацияТоваров'], 'СчетФактураВыданный':['Document.РеализацияТоваров'],
             'СчетФактураПолученный':['Document.ПоступлениеТоваров'], 'СчетФактураАвансовый':['Document.ПоступлениеДенег'],
             'СчетФактураКорректировочный':['Document.ВозвратПокупателя'], 'ПоступлениеДенег':['Document.РеализацияТоваров']}
    document_attributes = common + (['НомерДокументаСогласования: String(40)', 'ДатаДокументаСогласования: Date'] if name == 'СчетФактураКорректировочный' else [])
    add('Document', name, attributes=document_attributes, tabularSections=sections, registerRecords=records, basedOn=based.get(name, []),
        numerator='DocumentNumerator.СчетаФактурыПродаж' if name in seller_invoices else '',
        postInPrivilegedMode=True, unpostInPrivilegedMode=True)

for name in ['ТорговыеРасчеты','ТорговыеОперации','ЗащитаЗаписи','БухгалтерскийУчет','НалоговыйУчетТорговли','ПечатьТорговыхДокументов','ЗаполнениеДемо']:
    add('CommonModule', name, server=True, serverCall=True, externalConnection=True)
for name in ['ОстаткиТоваров','РезервыИЗаказы','АнализПродаж','Взаиморасчеты','ОборотноСальдоваяВедомость','КарточкаСчета',
             'КнигаПокупок','КнигаПродаж','РасчетНДС','НалогНаПрибыль']:
    add('Report', name)
add('DataProcessor', 'РабочееМесто', attributes=['Информация: String(1000)'])
(DEFINITIONS / 'metadata.json').write_text(json.dumps(objects, ensure_ascii=False, indent=2) + '\n', encoding='utf-8')
print(f'Wrote {len(objects)} declarative metadata definitions')
