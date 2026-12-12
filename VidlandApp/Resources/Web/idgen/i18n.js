/*
 * 维兰德公国 · 证件制发终端 · 六语言词库
 * 格式：D[key] = { en, es, fr, zh, zht, ru }
 * 说明：界面文案与证件内文共用；zh / zht 为人工撰写，非机械简繁直转。
 */
(function (root) {
  'use strict';

  var LANGS = ['en', 'es', 'fr', 'zh', 'zht', 'ru'];
  var NAMES = {
    en: 'English', es: 'Español', fr: 'Français',
    zh: '简体中文', zht: '繁體中文', ru: 'Русский'
  };

  var D = {
    /* ---------- 界面 ---------- */
    brand: {
      en: 'Grand Duchy of Vidland · Document Issuance Terminal',
      es: 'Gran Ducado de Vidland · Terminal de emisión de documentos',
      fr: 'Grand-Duché de Vidland · Terminal de délivrance des documents',
      zh: '维兰德公国 · 证件制发终端',
      zht: '維蘭德公國 · 證件製發終端',
      ru: 'Великое герцогство Видланд · Терминал выдачи документов'
    },
    badge: {
      en: 'INTERNAL · SPECIMEN', es: 'INTERNO · ESPÉCIMEN',
      fr: 'INTERNE · SPÉCIMEN', zh: '内部程序 · 样本',
      zht: '內部程序 · 樣本', ru: 'ВНУТРЕННЕЕ · ОБРАЗЕЦ'
    },
    hintInternal: {
      en: 'Fictional-world prop only. Every export carries a SPECIMEN mark and is not valid outside Vidland.',
      es: 'Solo utilería del mundo ficticio. Toda exportación lleva marca ESPÉCIMEN y no es válida fuera de Vidland.',
      fr: 'Accessoire de fiction uniquement. Chaque export porte la mention SPÉCIMEN et n’est pas valable hors de Vidland.',
      zh: '仅限虚构世界内部演示。所有导出件均带样本标识，不可用于维兰德以外的任何现实场景。',
      zht: '僅限虛構世界內部演示。所有匯出件均帶樣本標識，不可用於維蘭德以外的任何現實場景。',
      ru: 'Только для вымышленного мира. Каждый экспорт помечен как ОБРАЗЕЦ и не действителен вне Видланда.'
    },
    langLabel: {
      en: 'Language', es: 'Idioma', fr: 'Langue', zh: '界面语言',
      zht: '介面語言', ru: 'Язык'
    },
    tabId: {
      en: 'Identity Card', es: 'Tarjeta de identidad', fr: 'Carte d’identité',
      zh: '居民身份证', zht: '居民身份證', ru: 'Удостоверение личности'
    },
    tabPassport: {
      en: 'Passport Page', es: 'Página del pasaporte', fr: 'Page du passeport',
      zh: '护照资料页', zht: '護照資料頁', ru: 'Страница паспорта'
    },
    tabVisa: {
      en: 'Entry Visa', es: 'Visa de entrada', fr: 'Visa d’entrée',
      zh: '入境签证', zht: '入境簽證', ru: 'Въездная виза'
    },
    grpIdentity: {
      en: 'Holder', es: 'Titular', fr: 'Titulaire', zh: '持有人信息',
      zht: '持有人資訊', ru: 'Владелец'
    },
    grpDates: {
      en: 'Validity', es: 'Validez', fr: 'Validité', zh: '日期与编号',
      zht: '日期與編號', ru: 'Сроки и номер'
    },
    grpSecurity: {
      en: 'Issuance & security', es: 'Emisión y seguridad', fr: 'Délivrance et sécurité',
      zh: '签发与防伪', zht: '簽發與防偽', ru: 'Выдача и защита'
    },
    grpMedia: {
      en: 'Portrait & signature', es: 'Foto y firma', fr: 'Photo et signature',
      zh: '照片与签字', zht: '照片與簽字', ru: 'Фото и подпись'
    },
    fldName: {
      en: 'Full name', es: 'Nombre completo', fr: 'Nom complet', zh: '姓名',
      zht: '姓名', ru: 'Полное имя'
    },
    fldRoman: {
      en: 'Romanized name (MRZ)', es: 'Nombre romanizado (MRZ)',
      fr: 'Nom romanisé (MRZ)', zh: '拉丁转写（机读码）',
      zht: '拉丁轉寫（機讀碼）', ru: 'Латиница (MRZ)'
    },
    fldSex: {
      en: 'Sex', es: 'Sexo', fr: 'Sexe', zh: '性别', zht: '性別', ru: 'Пол'
    },
    sexM: { en: 'M', es: 'M', fr: 'M', zh: '男', zht: '男', ru: 'М' },
    sexF: { en: 'F', es: 'F', fr: 'F', zh: '女', zht: '女', ru: 'Ж' },
    sexX: { en: 'X', es: 'X', fr: 'X', zh: 'X', zht: 'X', ru: 'X' },
    fldDob: {
      en: 'Date of birth', es: 'Fecha de nacimiento', fr: 'Date de naissance',
      zh: '出生日期', zht: '出生日期', ru: 'Дата рождения'
    },
    fldIssue: {
      en: 'Date of issue', es: 'Fecha de emisión', fr: 'Date de délivrance',
      zh: '签发日期', zht: '簽發日期', ru: 'Дата выдачи'
    },
    fldExpiry: {
      en: 'Valid until', es: 'Válido hasta', fr: 'Valable jusqu’au',
      zh: '有效期至', zht: '有效期至', ru: 'Действует до'
    },
    fldNo: {
      en: 'Document number', es: 'Número de documento', fr: 'Numéro de document',
      zh: '证件号码', zht: '證件號碼', ru: 'Номер документа'
    },
    fldNat: {
      en: 'Nationality', es: 'Nacionalidad', fr: 'Nationalité',
      zh: '国籍', zht: '國籍', ru: 'Гражданство'
    },
    fldIssuer: {
      en: 'Issuing seal', es: 'Sello emisor', fr: 'Sceau émetteur',
      zh: '签发印章', zht: '簽發印章', ru: 'Печать'
    },
    fldCategory: {
      en: 'Category', es: 'Categoría', fr: 'Catégorie', zh: '类别',
      zht: '類別', ru: 'Категория'
    },
    fldPlace: {
      en: 'Place of issue', es: 'Lugar de emisión', fr: 'Lieu de délivrance',
      zh: '签发地', zht: '簽發地', ru: 'Место выдачи'
    },
    issuerChancellery: {
      en: 'Grand Ducal Chancellery', es: 'Cancillería Ducal',
      fr: 'Chancellerie grand-ducale', zh: '大公政务署',
      zht: '大公政務署', ru: 'Великогерцогская канцелярия'
    },
    issuerMinistry: {
      en: 'Ministry of Naturalisation', es: 'Ministerio de Naturalización',
      fr: 'Ministère de la Naturalisation', zh: '归化部',
      zht: '歸化部', ru: 'Министерство натурализации'
    },
    issuerSecurity: {
      en: 'State Security Department', es: 'Departamento de Seguridad del Estado',
      fr: 'Département de la Sûreté de l’État', zh: '安全部',
      zht: '安全部', ru: 'Департамент госбезопасности'
    },
    catC: { en: 'C · Visitor', es: 'C · Visitante', fr: 'C · Visiteur', zh: 'C · 访问', zht: 'C · 訪問', ru: 'C · Гость' },
    catD: { en: 'D · Resident', es: 'D · Residente', fr: 'D · Résident', zh: 'D · 居留', zht: 'D · 居留', ru: 'D · Житель' },
    catRes: { en: 'RES · Permanent', es: 'RES · Permanente', fr: 'RES · Permanent', zh: 'RES · 永居', zht: 'RES · 永居', ru: 'RES · Постоянный' },
    catCit: { en: 'CIT · Citizen', es: 'CIT · Ciudadano', fr: 'CIT · Citoyen', zh: 'CIT · 公民', zht: 'CIT · 公民', ru: 'CIT · Гражданин' },
    btnGenNo: { en: 'Generate no.', es: 'Generar número', fr: 'Générer n°', zh: '生成编号', zht: '產生編號', ru: 'Создать номер' },
    btnRandom: { en: 'Fill sample', es: 'Rellenar ejemplo', fr: 'Remplir exemple', zh: '填入样本数据', zht: '填入樣本資料', ru: 'Заполнить пример' },
    photoTitle: { en: 'Portrait', es: 'Fotografía', fr: 'Photographie', zh: '证件照片', zht: '證件照片', ru: 'Фотография' },
    photoHint: {
      en: 'Drop an image or click to upload', es: 'Arrastre una imagen o haga clic',
      fr: 'Déposez une image ou cliquez', zh: '点击上传或拖入图片',
      zht: '點擊上傳或拖入圖片', ru: 'Нажмите или перетащите изображение'
    },
    btnClearPhoto: { en: 'Clear', es: 'Borrar', fr: 'Effacer', zh: '清除', zht: '清除', ru: 'Очистить' },
    sigTitle: { en: 'Signature', es: 'Firma', fr: 'Signature', zh: '持证人签字', zht: '持有人簽字', ru: 'Подпись' },
    sigHint: { en: 'Draw with mouse or touch', es: 'Dibuje con ratón o dedo', fr: 'Dessinez à la souris ou au doigt', zh: '用鼠标或手指书写', zht: '用滑鼠或手指書寫', ru: 'Нарисуйте мышью или пальцем' },
    btnClearSig: { en: 'Clear signature', es: 'Borrar firma', fr: 'Effacer la signature', zh: '清除签字', zht: '清除簽字', ru: 'Очистить подпись' },
    grainLabel: { en: 'Paper grain', es: 'Grano del papel', fr: 'Grain du papier', zh: '纸张颗粒', zht: '紙張顆粒', ru: 'Зерно бумаги' },
    holoLabel: { en: 'Hologram', es: 'Holograma', fr: 'Hologramme', zh: '全息强度', zht: '全息強度', ru: 'Голограмма' },
    tiltLabel: { en: 'Seal tilt', es: 'Inclinación del sello', fr: 'Inclinaison du sceau', zh: '印章倾角', zht: '印章傾角', ru: 'Наклон печати' },
    btnPng: { en: 'Export PNG', es: 'Exportar PNG', fr: 'Exporter PNG', zh: '导出 PNG', zht: '匯出 PNG', ru: 'Экспорт PNG' },
    btnJpg: { en: 'Export JPG', es: 'Exportar JPG', fr: 'Exporter JPG', zh: '导出 JPG', zht: '匯出 JPG', ru: 'Экспорт JPG' },
    btnPdf: { en: 'Export PDF', es: 'Exportar PDF', fr: 'Exporter PDF', zh: '导出 PDF', zht: '匯出 PDF', ru: 'Экспорт PDF' },
    btnReset: { en: 'Reset', es: 'Restablecer', fr: 'Réinitialiser', zh: '重置', zht: '重設', ru: 'Сброс' },
    zoomLabel: { en: 'Preview', es: 'Vista previa', fr: 'Aperçu', zh: '预览', zht: '預覽', ru: 'Предпросмотр' },
    statusReady: { en: 'Ready', es: 'Listo', fr: 'Prêt', zh: '就绪', zht: '就緒', ru: 'Готово' },
    statusExport: { en: 'Exported', es: 'Exportado', fr: 'Exporté', zh: '已导出', zht: '已匯出', ru: 'Экспортировано' },

    /* ---------- 证件内文 ---------- */
    state: {
      en: 'GRAND DUCHY OF VIDLAND', es: 'GRAN DUCADO DE VIDLAND',
      fr: 'GRAND-DUCHÉ DE VIDLAND', zh: '维兰德公国',
      zht: '維蘭德公國', ru: 'КНЯЖЕСТВО ВИДЛАНД'
    },
    registry: {
      en: 'CENTRAL REGISTRY · CHANCERY', es: 'REGISTRO CENTRAL · CANCELLERÍA',
      fr: 'REGISTRE CENTRAL · CHANCELLERIE', zh: '政务署中央登记处',
      zht: '政務署中央登記處', ru: 'ЦЕНТРАЛЬНЫЙ РЕЕСТР · КАНЦЕЛЯРИЯ'
    },
    typeId: {
      en: 'RESIDENT IDENTITY CARD', es: 'TARJETA DE IDENTIDAD DE RESIDENTE',
      fr: 'CARTE D’IDENTITÉ DE RÉSIDENT', zh: '居民身份证',
      zht: '居民身份證', ru: 'УДОСТОВЕРЕНИЕ ЖИТЕЛЯ'
    },
    typePassport: {
      en: 'PASSPORT · BIOGRAPHICAL PAGE', es: 'PASAPORTE · PÁGINA BIOGRÁFICA',
      fr: 'PASSEPORT · PAGE BIOGRAPHIQUE', zh: '护照资料页',
      zht: '護照資料頁', ru: 'ПАСПОРТ · БИОГРАФИЧЕСКАЯ СТРАНИЦА'
    },
    typeVisa: {
      en: 'ENTRY VISA', es: 'VISA DE ENTRADA', fr: 'VISA D’ENTRÉE',
      zh: '入境签证', zht: '入境簽證', ru: 'ВЪЕЗДНАЯ ВИЗА'
    },
    lName: {
      en: 'Surname / Given names', es: 'Apellido / Nombres',
      fr: 'Nom / Prénoms', zh: '姓 / 名', zht: '姓 / 名',
      ru: 'Фамилия / Имя'
    },
    lSex: { en: 'Sex', es: 'Sexo', fr: 'Sexe', zh: '性别', zht: '性別', ru: 'Пол' },
    lDob: {
      en: 'Date of birth', es: 'Fecha de nacimiento', fr: 'Date de naissance',
      zh: '出生日期', zht: '出生日期', ru: 'Дата рождения'
    },
    lIssue: {
      en: 'Date of issue', es: 'Fecha de emisión', fr: 'Date de délivrance',
      zh: '签发日期', zht: '簽發日期', ru: 'Дата выдачи'
    },
    lExpiry: {
      en: 'Valid until', es: 'Válido hasta', fr: 'Valable jusqu’au',
      zh: '有效期至', zht: '有效期至', ru: 'Действует до'
    },
    lNo: {
      en: 'Document no.', es: 'Número de documento', fr: 'Numéro de document',
      zh: '证件号码', zht: '證件號碼', ru: 'Номер документа'
    },
    lNat: {
      en: 'Nationality', es: 'Nacionalidad', fr: 'Nationalité',
      zh: '国籍', zht: '國籍', ru: 'Гражданство'
    },
    lIssuer: {
      en: 'Issuing authority', es: 'Autoridad emisora', fr: 'Autorité émettrice',
      zh: '签发机关', zht: '簽發機關', ru: 'Орган выдачи'
    },
    lCat: { en: 'Category', es: 'Categoría', fr: 'Catégorie', zh: '类别', zht: '類別', ru: 'Категория' },
    lPlace: {
      en: 'Place of issue', es: 'Lugar de emisión', fr: 'Lieu de délivrance',
      zh: '签发地', zht: '簽發地', ru: 'Место выдачи'
    },
    lSig: {
      en: 'Signature of holder', es: 'Firma del titular', fr: 'Signature du titulaire',
      zh: '持证人签名', zht: '持有人簽名', ru: 'Подпись владельца'
    },
    lPhoto: { en: 'PHOTO', es: 'FOTO', fr: 'PHOTO', zh: '照片', zht: '照片', ru: 'ФОТО' },
    specimen: {
      en: 'SPECIMEN', es: 'ESPÉCIMEN', fr: 'SPÉCIMEN',
      zh: '样本', zht: '樣本', ru: 'ОБРАЗЕЦ'
    },
    notValid: {
      en: 'NOT A VALID DOCUMENT', es: 'DOCUMENTO NO VÁLIDO',
      fr: 'DOCUMENT NON VALIDE', zh: '非有效证件',
      zht: '非有效證件', ru: 'НЕДЕЙСТВИТЕЛЬНЫЙ ДОКУМЕНТ'
    },
    mrzTitle: {
      en: 'MACHINE READABLE ZONE · SPECIMEN',
      es: 'ZONA LEGIBLE POR MÁQUINA · ESPÉCIMEN',
      fr: 'ZONE LISIBLE PAR MACHINE · SPÉCIMEN',
      zh: '机读区 · 样本', zht: '機讀區 · 樣本',
      ru: 'МАШИННОЧИТАЕМАЯ ЗОНА · ОБРАЗЕЦ'
    },
    securityLine: {
      en: 'VLD SECURITY PRINT · SPECIMEN · VLD SECURITY PRINT',
      es: 'IMPRESIÓN DE SEGURIDAD VLD · ESPÉCIMEN',
      fr: 'IMPRESSION DE SÉCURITÉ VLD · SPÉCIMEN',
      zh: '维兰德安全底纹 · 样本 · VLD SECURITY PRINT',
      zht: '維蘭德安全底紋 · 樣本 · VLD SECURITY PRINT',
      ru: 'ЗАЩИТНАЯ ПЕЧАТЬ VLD · ОБРАЗЕЦ'
    },
    visaNote: {
      en: 'Entry permitted once during validity. Not transferable.',
      es: 'Entrada permitida una vez durante la validez. No transferible.',
      fr: 'Entrée autorisée une fois pendant la validité. Non transférable.',
      zh: '有效期内准予入境一次，不得转让。',
      zht: '有效期內准予入境一次，不得轉讓。',
      ru: 'Въезд разрешён один раз в срок действия. Не передаётся.'
    },
    visaDept: {
      en: 'Immigration & Customs Administration',
      es: 'Administración de Inmigración y Aduanas',
      fr: 'Administration de l’Immigration et des Douanes',
      zh: '移民与关务总局', zht: '移民與關務總局',
      ru: 'Управление по миграции и таможне'
    },
    issuedAt: {
      en: 'Issued at', es: 'Emitido en', fr: 'Délivré à',
      zh: '签发于', zht: '簽發於', ru: 'Выдано в'
    },

    /* ---------- 界面 · 最高国玺与全文自定义 ---------- */
    grpAdvanced: {
      en: 'Full text overrides', es: 'Sustitución de todo el texto',
      fr: 'Remplacement de tous les textes', zh: '全文自定义',
      zht: '全文自訂', ru: 'Полная замена текста'
    },
    btnAdvanced: {
      en: 'Show text overrides', es: 'Mostrar sustituciones',
      fr: 'Afficher les remplacements', zh: '展开全文自定义',
      zht: '展開全文自訂', ru: 'Показать замены текста'
    },
    hintDocEnglish: {
      en: 'Document layout text is always English. The language selector only changes this control panel.',
      es: 'El texto de los documentos siempre es inglés. El idioma solo cambia este panel.',
      fr: 'Le texte des documents reste en anglais. La langue ne change que ce panneau.',
      zh: '证件版面文字固定为英文；语言选择只影响操作面板。',
      zht: '證件版面文字固定為英文；語言選擇只影響操作面板。',
      ru: 'Текст документов всегда на английском. Язык меняет только панель управления.'
    },
    hintOverrides: {
      en: 'Leave a field empty to use the default English wording.',
      es: 'Deje un campo vacío para usar el texto inglés predeterminado.',
      fr: 'Laissez un champ vide pour utiliser le libellé anglais par défaut.',
      zh: '留空即使用默认英文文案。',
      zht: '留空即使用預設英文文案。',
      ru: 'Оставьте поле пустым, чтобы использовать английский текст по умолчанию.'
    },
    fldStateText: { en: 'State name', es: 'Nombre del Estado', fr: 'Nom de l’État', zh: '国名文字', zht: '國名文字', ru: 'Название государства' },
    fldRegistryText: { en: 'Registry line', es: 'Línea del registro', fr: 'Ligne du registre', zh: '登记机关文字', zht: '登記機關文字', ru: 'Строка реестра' },
    fldTitleText: { en: 'Document title', es: 'Título del documento', fr: 'Titre du document', zh: '证件标题', zht: '證件標題', ru: 'Заголовок документа' },
    fldIssuerName: { en: 'Issuing authority text', es: 'Texto de la autoridad', fr: 'Texte de l’autorité', zh: '签发机关文字', zht: '簽發機關文字', ru: 'Текст органа выдачи' },
    fldCategoryText: { en: 'Category text', es: 'Texto de categoría', fr: 'Texte de catégorie', zh: '类别文字', zht: '類別文字', ru: 'Текст категории' },
    fldNoteText: { en: 'Footer note', es: 'Nota al pie', fr: 'Note de bas de page', zh: '备注文字', zht: '備註文字', ru: 'Примечание' },
    fldDeptText: { en: 'Department line', es: 'Línea del departamento', fr: 'Ligne du département', zh: '主管机关文字', zht: '主管機關文字', ru: 'Строка ведомства' },
    fldSecurityText: { en: 'Security microtext', es: 'Microtexto de seguridad', fr: 'Microtexte de sécurité', zh: '安全底纹文字', zht: '安全底紋文字', ru: 'Защитный микротекст' },
    fldSpecimenText: { en: 'Specimen word', es: 'Palabra ESPÉCIMEN', fr: 'Mot SPÉCIMEN', zh: '样本标识文字', zht: '樣本標識文字', ru: 'Слово ОБРАЗЕЦ' },
    fldNotValidText: { en: 'Validity disclaimer', es: 'Aviso de validez', fr: 'Avertissement de validité', zh: '非有效证件文字', zht: '非有效證件文字', ru: 'Предупреждение о недействительности' },
    fldMrzTitleText: { en: 'MRZ caption', es: 'Título de la MRZ', fr: 'Légende de la MRZ', zh: '机读区标题', zht: '機讀區標題', ru: 'Заголовок MRZ' },
    fldSealLegend: { en: 'Seal outer legend', es: 'Leyenda exterior del sello', fr: 'Légende extérieure du sceau', zh: '印章外圈铭文', zht: '印章外圈銘文', ru: 'Внешняя легенда печати' },
    fldSealFoot: { en: 'Seal lower legend', es: 'Leyenda inferior del sello', fr: 'Légende inférieure du sceau', zh: '印章下款铭文', zht: '印章下款銘文', ru: 'Нижняя легенда печати' },
    fldSealMotto: { en: 'Seal motto', es: 'Lema del sello', fr: 'Devise du sceau', zh: '印章飘带铭文', zht: '印章飄帶銘文', ru: 'Девиз печати' },
    fldLabelName: { en: 'Name label', es: 'Etiqueta de nombre', fr: 'Libellé du nom', zh: '姓名字段标题', zht: '姓名欄位標題', ru: 'Подпись поля имени' },
    fldLabelRoman: { en: 'Romanized-name label', es: 'Etiqueta de nombre romanizado', fr: 'Libellé du nom romanisé', zh: '拉丁转写字段标题', zht: '拉丁轉寫欄位標題', ru: 'Подпись поля латиницы' },
    fldLabelSex: { en: 'Sex label', es: 'Etiqueta de sexo', fr: 'Libellé du sexe', zh: '性别字段标题', zht: '性別欄位標題', ru: 'Подпись поля пола' },
    fldLabelDob: { en: 'Birth-date label', es: 'Etiqueta de nacimiento', fr: 'Libellé de naissance', zh: '出生日期字段标题', zht: '出生日期欄位標題', ru: 'Подпись поля рождения' },
    fldLabelIssue: { en: 'Issue-date label', es: 'Etiqueta de emisión', fr: 'Libellé de délivrance', zh: '签发日期字段标题', zht: '簽發日期欄位標題', ru: 'Подпись поля выдачи' },
    fldLabelExpiry: { en: 'Expiry label', es: 'Etiqueta de validez', fr: 'Libellé de validité', zh: '有效期字段标题', zht: '有效期欄位標題', ru: 'Подпись поля срока' },
    fldLabelNo: { en: 'Number label', es: 'Etiqueta de número', fr: 'Libellé du numéro', zh: '证件号码字段标题', zht: '證件號碼欄位標題', ru: 'Подпись поля номера' },
    fldLabelNat: { en: 'Nationality label', es: 'Etiqueta de nacionalidad', fr: 'Libellé de nationalité', zh: '国籍字段标题', zht: '國籍欄位標題', ru: 'Подпись поля гражданства' },
    fldLabelIssuer: { en: 'Authority label', es: 'Etiqueta de autoridad', fr: 'Libellé d’autorité', zh: '签发机关字段标题', zht: '簽發機關欄位標題', ru: 'Подпись поля органа' },
    fldLabelCat: { en: 'Category label', es: 'Etiqueta de categoría', fr: 'Libellé de catégorie', zh: '类别字段标题', zht: '類別欄位標題', ru: 'Подпись поля категории' },
    fldLabelPlace: { en: 'Place label', es: 'Etiqueta de lugar', fr: 'Libellé du lieu', zh: '签发地字段标题', zht: '簽發地欄位標題', ru: 'Подпись поля места' },
    fldLabelSig: { en: 'Signature label', es: 'Etiqueta de firma', fr: 'Libellé de signature', zh: '签名字段标题', zht: '簽字欄位標題', ru: 'Подпись поля подписи' },
    fldLabelPhoto: { en: 'Photo placeholder text', es: 'Texto del recuadro de foto', fr: 'Texte du cadre photo', zh: '照片占位文字', zht: '照片佔位文字', ru: 'Текст рамки фото' },

    /* ---------- PR / TR / 检测模块 ---------- */
    tabPr: { en: 'PR Permit', es: 'Permiso PR', fr: 'Titre PR', zh: '永久居留 PR', zht: '永久居留 PR', ru: 'Вид на ЖП' },
    tabTr: { en: 'TR Permit', es: 'Permiso TR', fr: 'Titre TR', zh: '临时居留 TR', zht: '臨時居留 TR', ru: 'Вид на ВП' },
    typePr: {
      en: 'PERMANENT RESIDENCE PERMIT', es: 'PERMISO DE RESIDENCIA PERMANENTE',
      fr: 'TITRE DE SÉJOUR PERMANENT', zh: '永久居留许可',
      zht: '永久居留許可', ru: 'ВИД НА ПОСТОЯННОЕ ПРЕБЫВАНИЕ'
    },
    typeTr: {
      en: 'TEMPORARY RESIDENCE PERMIT', es: 'PERMISO DE RESIDENCIA TEMPORAL',
      fr: 'TITRE DE SÉJOUR TEMPORAIRE', zh: '临时居留许可',
      zht: '臨時居留許可', ru: 'ВИД НА ВРЕМЕННОЕ ПРЕБЫВАНИЕ'
    },
    issuerSupreme: {
      en: 'GRAND DUCAL SEAL', es: 'SELLO GRAN DUCAL',
      fr: 'SCEAU GRAND-DUCAL', zh: '大公印',
      zht: '大公印', ru: 'ВЕЛИКОГЕРЦОГСКАЯ ПЕЧАТЬ'
    },
    grpVerify: {
      en: 'Authenticity & tamper check', es: 'Verificación de autenticidad',
      fr: 'Vérification d’authenticité', zh: '真伪与篡改检测',
      zht: '真偽與竄改檢測', ru: 'Проверка подлинности'
    },
    verifyHint: {
      en: 'Import an exported PNG/JPG or PDF. Checks QR payload, hidden hash, serial checksum and overt security regions.',
      es: 'Importe un PNG/JPG o PDF exportado. Verifica QR, hash oculto, checksum y zonas de seguridad visibles.',
      fr: 'Importez un PNG/JPG ou PDF exporté. Vérifie le QR, le hash caché, la somme de contrôle et les zones de sécurité visibles.',
      zh: '导入导出的 PNG/JPG 或 PDF。检查二维码载荷、隐性哈希、编号校验位与显性防伪区域。',
      zht: '匯入匯出的 PNG/JPG 或 PDF。檢查二維碼酬載、隱性雜湊、編號檢查碼與顯性防偽區域。',
      ru: 'Импортируйте экспортированный PNG/JPG или PDF. Проверяет QR, скрытый хэш, контрольную цифру и видимые защитные зоны.'
    },
    verifyPick: { en: 'Choose image or PDF', es: 'Elegir imagen o PDF', fr: 'Choisir image ou PDF', zh: '选择图片或 PDF', zht: '選擇圖片或 PDF', ru: 'Выбрать изображение или PDF' },
    btnVerify: { en: 'Run check', es: 'Ejecutar verificación', fr: 'Lancer la vérification', zh: '开始检测', zht: '開始檢測', ru: 'Проверить' },
    verifyReading: { en: 'Reading file…', es: 'Leyendo archivo…', fr: 'Lecture du fichier…', zh: '正在读取文件…', zht: '正在讀取檔案…', ru: 'Чтение файла…' },
    resultGenuine: { en: 'GENUINE · NO TAMPERING DETECTED', es: 'AUTÉNTICO · SIN ALTERACIONES', fr: 'AUTHENTIQUE · AUCUNE ALTÉRATION', zh: '通过：未发现篡改', zht: '通過：未發現竄改', ru: 'ПОДЛИННО · ИЗМЕНЕНИЙ НЕ ОБНАРУЖЕНО' },
    resultTampered: { en: 'TAMPERED OR NOT ISSUED BY THIS TERMINAL', es: 'ALTERADO O NO EMITIDO POR ESTE TERMINAL', fr: 'ALTÉRÉ OU NON ÉMIS PAR CE TERMINAL', zh: '存疑：疑似篡改或非本终端签发', zht: '存疑：疑似竄改或非本終端簽發', ru: 'ИЗМЕНЁН ИЛИ НЕ ВЫДАН ЭТИМ ТЕРМИНАЛОМ' },
    checkQr: { en: 'QR payload structure', es: 'Estructura del QR', fr: 'Structure du QR', zh: '二维码载荷结构', zht: '二維碼酬載結構', ru: 'Структура QR' },
    checkAuth: { en: 'Hidden AUTH hash', es: 'Hash oculto AUTH', fr: 'Hash caché AUTH', zh: '隐性 AUTH 哈希', zht: '隱性 AUTH 雜湊', ru: 'Скрытый хэш AUTH' },
    checkPdf: { en: 'PDF security metadata', es: 'Metadatos de seguridad PDF', fr: 'Métadonnées PDF', zh: 'PDF 安全元数据', zht: 'PDF 安全中繼資料', ru: 'Метаданные PDF' },
    checkSerial: { en: 'Document number checksum', es: 'Checksum del número', fr: 'Somme de contrôle du numéro', zh: '证件号码校验位', zht: '證件號碼檢查碼', ru: 'Контрольная цифра номера' },
    checkSeal: { en: 'Overt seal ink present', es: 'Tinta del sello visible', fr: 'Encre du sceau visible', zh: '显性印章墨迹', zht: '顯性印章墨跡', ru: 'Видимые чернила печати' },
    checkHolo: { en: 'Overt hologram band', es: 'Banda holográfica visible', fr: 'Bande holographique visible', zh: '显性全息带', zht: '顯性全息帶', ru: 'Видимая голограмма' },
    checkMicro: { en: 'Overt microprint density', es: 'Densidad de microtexto', fr: 'Densité du microtexte', zh: '显性微缩文字密度', zht: '顯性微縮文字密度', ru: 'Плотность микротекста' },
    pass: { en: 'PASS', es: 'OK', fr: 'OK', zh: '通过', zht: '通過', ru: 'НОРМА' },
    fail: { en: 'FAIL', es: 'FALLO', fr: 'ÉCHEC', zh: '异常', zht: '異常', ru: 'ОШИБКА' },
    na: { en: 'N/A', es: 'N/A', fr: 'N/A', zh: '不适用', zht: '不適用', ru: 'Н/Д' },
    warn: { en: 'NOTE', es: 'NOTA', fr: 'NOTE', zh: '提示', zht: '提示', ru: 'ЗАМЕЧАНИЕ' },

    fldDecision: { en: 'Visa decision', es: 'Decisión de visa', fr: 'Décision du visa', zh: '签证结论', zht: '簽證結論', ru: 'Решение по визе' },
    checkDecision: { en: 'Overt decision stamp', es: 'Sello visible de decisión', fr: 'Cachet visible de décision', zh: '显性签证结论印', zht: '顯性簽證結論印', ru: 'Видимый штамп решения' },
    checkSig: { en: 'Digital signature (ECDSA-256)', es: 'Firma digital (ECDSA-256)', fr: 'Signature numérique (ECDSA-256)', zh: '数字签名验签（ECDSA-256）', zht: '數位簽章驗簽（ECDSA-256）', ru: 'Цифровая подпись (ECDSA-256)' },
    resultCounterfeit: { en: 'COUNTERFEIT · SIGNATURE NOT FROM OFFICIAL KEY', es: 'FALSIFICADO · FIRMA NO OFICIAL', fr: 'CONTREFAIT · SIGNATURE NON OFFICIELLE', zh: '高仿件 · 签名非官方密钥签发', zht: '高仿件 · 簽章非官方密鑰簽發', ru: 'ПОДДЕЛКА · ПОДПИСЬ НЕ ОФИЦИАЛЬНАЯ' },
    resultLegacy: { en: 'LEGACY FILE · PLEASE RE-EXPORT FROM THIS TERMINAL', es: 'ARCHIVO ANTIGUO · VUELVA A EXPORTARLO', fr: 'FICHIER ANCIEN · RÉEXPORTEZ-LE', zh: '旧版文件 · 请用当前终端重新导出', zht: '舊版檔案 · 請用當前終端重新匯出', ru: 'УСТАРЕВШИЙ ФАЙЛ · ПОВТОРНО ЭКСПОРТИРУЙТЕ' },
    resultNoMeta: { en: 'NO TERMINAL SECURITY METADATA · USE "EXPORT PDF", NOT BROWSER PRINT', es: 'SIN METADATOS DE SEGURIDAD · USE "EXPORTAR PDF", NO IMPRIMIR', fr: 'AUCUNE MÉTADONNÉE DE SÉCURITÉ · UTILISEZ « EXPORTER PDF »', zh: '该文件没有本终端安全元数据 · 请用「导出 PDF」而非浏览器打印，并强制刷新终端后重试', zht: '該檔案沒有本終端安全中繼資料 · 請用「匯出 PDF」而非瀏覽器列印，並強制重新整理終端後重試', ru: 'НЕТ МЕТАДАННЫХ ТЕРМИНАЛА · ИСПОЛЬЗУЙТЕ «ЭКСПОРТ PDF»' },
    btnPrint: { en: 'Print', es: 'Imprimir', fr: 'Imprimer', zh: '打印', zht: '列印', ru: 'Печать' },
    btnReload: { en: 'Hard reload', es: 'Recargar', fr: 'Recharger', zh: '强制重载', zht: '強制重載', ru: 'Перезагрузить' },
    buildTag: { en: 'BUILD 10', es: 'BUILD 10', fr: 'BUILD 10', zh: '版本 10', zht: '版本 10', ru: 'СБОРКА 10' },
    btnSelfTest: { en: 'Terminal self-test', es: 'Autoprueba del terminal', fr: 'Autotest du terminal', zh: '终端自检', zht: '終端自檢', ru: 'Самопроверка терминала' },
    verifyKernel: { en: 'Kernel', es: 'Núcleo', fr: 'Noyau', zh: '检测内核', zht: '檢測內核', ru: 'Ядро' },
    qrDecoded: { en: 'QR decoded', es: 'QR leído', fr: 'QR décodé', zh: '二维码已解码', zht: '二維碼已解碼', ru: 'QR распознан' },
    qrNotDecoded: { en: 'QR not decoded', es: 'QR no leído', fr: 'QR non décodé', zh: '二维码未解码', zht: '二維碼未解碼', ru: 'QR не распознан' },
    qrFromMeta: { en: 'QR from metadata', es: 'QR desde metadatos', fr: 'QR depuis métadonnées', zh: '二维码取自元数据', zht: '二維碼取自中繼資料', ru: 'QR из метаданных' },
    metaFound: { en: 'PDF metadata found', es: 'Metadatos PDF presentes', fr: 'Métadonnées PDF présentes', zh: 'PDF 元数据存在', zht: 'PDF 中繼資料存在', ru: 'Метаданные PDF найдены' },
    metaMissing: { en: 'PDF metadata missing', es: 'Faltan metadatos PDF', fr: 'Métadonnées PDF absentes', zh: 'PDF 元数据缺失', zht: 'PDF 中繼資料缺失', ru: 'Метаданные PDF отсутствуют' },
    btnFullSig: { en: 'Full-screen signature', es: 'Firma a pantalla completa', fr: 'Signature plein écran', zh: '全屏签字', zht: '全屏簽字', ru: 'Подпись на весь экран' },
    sigFullscreenHint: { en: 'Sign here with mouse or touch, then save.', es: 'Firme aquí con ratón o dedo y guarde.', fr: 'Signez ici à la souris ou au doigt, puis enregistrez.', zh: '在此用鼠标或手指书写，完成后保存。', zht: '在此用滑鼠或手指書寫，完成後儲存。', ru: 'Подпишите мышью или пальцем, затем сохраните.' },
    btnSigSave: { en: 'Save signature', es: 'Guardar firma', fr: 'Enregistrer', zh: '保存签字', zht: '儲存簽字', ru: 'Сохранить' },
    btnSigCancel: { en: 'Cancel', es: 'Cancelar', fr: 'Annuler', zh: '取消', zht: '取消', ru: 'Отмена' }
  };

  function t(key, lang) {
    var row = D[key];
    if (!row) return key;
    if (LANGS.indexOf(lang) < 0) lang = 'zh';
    return row[lang] || row.en || key;
  }

  root.VDL_I18N = {
    LANGS: LANGS,
    NAMES: NAMES,
    D: D,
    t: t
  };
})(window);
