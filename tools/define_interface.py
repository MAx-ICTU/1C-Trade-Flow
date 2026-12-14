"""Declarative form, role and subsystem definitions consumed by profile generators."""
import json
from pathlib import Path
ROOT=Path(__file__).resolve().parents[1]
defs=ROOT/'definitions'
objects=json.loads((defs/'metadata.json').read_text(encoding='utf-8-sig'))
def write(folder,name,value):
    dest=defs/folder;dest.mkdir(exist_ok=True)
    (dest/(name+'.json')).write_text(json.dumps(value,ensure_ascii=False,indent=2)+'\n',encoding='utf-8')
def field(name,prefix='Объект',readonly=False):
    return dict(input=name,path=prefix+'.'+name,readOnly=readonly)
money=['ПоступлениеДенег','СписаниеДенег']
invoices=['СчетФактураПолученный','СчетФактураВыданный','СчетФактураАвансовый','СчетФактураКорректировочный']
printable=['ЗаказПокупателя','РеализацияТоваров','ВозвратПокупателя']+invoices
forms=[]
for obj in objects:
    kind,name=obj['type'],obj['name']
    if kind not in ['Catalog','Document']:continue
    elements=[];commands=[]
    if kind=='Catalog':
        elements=[field('Наименование'),field('Код')]
        elements += [field(a.split(':')[0]) for a in obj.get('attributes',[])]
        formname='ФормаЭлемента'
    else:
        formname='ФормаДокумента'
        basic=[field('Номер'),field('Дата'),field('Организация')]
        if name not in ['ЗакрытиеПериода','ПеремещениеТоваров']:basic += [field('Контрагент'),field('Договор')]
        if name not in money+['ЗакрытиеПериода']+invoices:basic += [field('Склад')]
        if name=='ПеремещениеТоваров':basic += [field('СкладПолучатель')]
        if name in ['РеализацияТоваров','ОтменаРезерва','ВозвратПокупателя']+invoices:basic += [field('Основание')]
        if name in money:basic += [field('БанковскийСчет'),field('ВидОперации'),field('Сумма')]
        if name=='ЗакрытиеПериода':basic += [field('МесяцЗакрытия')]
        if name in invoices:basic += [field('НомерВходящегоДокумента'),field('ДатаВходящегоДокумента'),dict(check='УсловияВычетаВыполнены',path='Объект.УсловияВычетаВыполнены')]
        if name=='СчетФактураКорректировочный':basic += [field('НомерДокументаСогласования'),field('ДатаДокументаСогласования')]
        elements=[dict(group='horizontalIfPossible',name='ГруппаШапка',children=basic)]
        for section,columns in obj.get('tabularSections',{}).items():
            if name in invoices and section=='Товары':continue
            names=[a.split(':')[0] for a in columns]
            names=[n for n in names if n not in ['ИдентификаторСтроки','СтрокаОснования','Себестоимость']]
            cols=[dict(input=section+n,path='Объект.'+section+'.'+n,readOnly=n in ['СуммаБезНДС','НДС','СуммаСНДС','СуммаАванса','НДСАванса']) for n in names]
            elements += [dict(table=section,path='Объект.'+section,changeRowSet=True,columns=cols)]
        if name not in money+['ЗакрытиеПериода']:
            elements += [dict(group='alwaysHorizontal',name='ГруппаИтоги',children=[field(n,readonly=True) for n in ['СуммаБезНДС','НДС','СуммаСНДС']])]
        elements += [field('Комментарий')]
        if name in printable:
            commands=[dict(name='Печать',action='Печать',title='Печать')]
            elements += [dict(autoCmdBar='ФормаКоманднаяПанель',children=[dict(button='ПечатьКнопка',command='Печать')])]
    spec=dict(title='',attributes=[dict(name='Объект',type=kind+'Object.'+name,main=True)],elements=elements,commands=commands)
    write('forms',name,spec)
    forms.append(dict(kind=kind,name=name,form=formname,print=name in printable))
write('forms','index',forms)

subsystems={
    'Продажи':['Document.'+n for n in ['ЗаказПокупателя','ОтменаРезерва','РеализацияТоваров','ВозвратПокупателя']]+['Report.РезервыИЗаказы','Report.АнализПродаж','Report.Взаиморасчеты'],
    'Склад':['Document.'+n for n in ['ВводНачальныхОстатков','ПоступлениеТоваров','ПеремещениеТоваров']]+['Report.ОстаткиТоваров','Catalog.Номенклатура','Catalog.Склады'],
    'Финансы':['Document.ПоступлениеДенег','Document.СписаниеДенег','Report.Взаиморасчеты','Catalog.БанковскиеСчета'],
    'РегламентированныйУчет':['Document.'+n for n in invoices+['ЗакрытиеПериода']]+['Report.'+n for n in ['ОборотноСальдоваяВедомость','КарточкаСчета','КнигаПокупок','КнигаПродаж','РасчетНДС','НалогНаПрибыль']],
    'Настройки':['Catalog.'+o['name'] for o in objects if o['type']=='Catalog']+['InformationRegister.СтавкиНалогов','DataProcessor.РабочееМесто']}
for name,content in subsystems.items():write('subsystems',name,dict(name=name,content=content))

docrights={'ОператорПродаж':['ЗаказПокупателя','ОтменаРезерва','РеализацияТоваров','ВозвратПокупателя'],
           'Кладовщик':['ПоступлениеТоваров','ПеремещениеТоваров'],
           'Бухгалтер':[o['name'] for o in objects if o['type']=='Document'],'Просмотр':[]}
baseconfig='Configuration: ThinClient, ThickClient, ExternalConnection, Output, SaveUserData, MainWindowModeNormal'
readable=['Catalog','Document','InformationRegister','AccumulationRegister','AccountingRegister','ChartOfAccounts','ChartOfCharacteristicTypes','Report','DataProcessor']
operational_catalogs={'Организации','Склады','ЕдиницыИзмерения','Номенклатура','Контрагенты','Договоры'}
operational_registers={'ТоварыНаСкладах','Резервы','ИсполнениеЗаказов'}
internal_registers={'СтавкиНалогов','ЖурналОпераций','ЗависимостиДокументов','ЗакрытыеПериоды','ДемоКлючи'}
def visible_to(role,kind,name):
    if role not in ['ОператорПродаж','Кладовщик']:return True
    if kind=='Catalog':return name in operational_catalogs
    if kind=='Document':return name in docrights[role]
    if kind=='InformationRegister':return name in internal_registers
    if kind=='AccumulationRegister':
        return name in operational_registers or (role=='ОператорПродаж' and name in {'Продажи','Возвраты','Расчеты','РаспределениеОплат'})
    if kind=='Report':return name in ({'ОстаткиТоваров','РезервыИЗаказы','АнализПродаж','Взаиморасчеты'} if role=='ОператорПродаж' else {'ОстаткиТоваров','РезервыИЗаказы'})
    return kind=='DataProcessor'
catalog_writes={'ОператорПродаж':{'Номенклатура','Контрагенты','Договоры'},'Кладовщик':{'Номенклатура','Склады','ЕдиницыИзмерения'}}
for role in ['ПолныеПрава','ОператорПродаж','Кладовщик','Бухгалтер','Просмотр']:
    rights=[baseconfig if role!='ПолныеПрава' else baseconfig+', Administration, DataAdministration, ActiveUsers, EventLog, InteractiveOpenExtDataProcessors']
    for obj in objects:
        kind,name=obj['type'],obj['name']
        if kind not in readable:continue
        if not visible_to(role,kind,name):continue
        edit=role=='ПолныеПрава' and kind not in ['Report','DataProcessor']
        if kind=='Document' and name in docrights.get(role,[]):edit=True
        if kind=='Catalog' and (role=='Бухгалтер' or name in catalog_writes.get(role,set())):edit=True
        if kind=='InformationRegister' and name=='СтавкиНалогов' and role=='Бухгалтер':edit=True
        rights.append(kind+'.'+name+(': @edit' if edit else ': @view'))
    allowed_subsystems={'ОператорПродаж':{'Продажи','Склад','Настройки'},'Кладовщик':{'Склад','Настройки'}}
    rights+=['Subsystem.'+n+': @view' for n in subsystems if role not in allowed_subsystems or n in allowed_subsystems[role]]
    write('roles',role,dict(name=role,setForAttributesByDefault=True,objects=rights))
print(f'Prepared {len(forms)} forms, {len(subsystems)} subsystems, 5 roles')
