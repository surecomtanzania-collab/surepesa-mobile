import 'package:flutter/foundation.dart';

/// App language. Most Wakala work in Kiswahili, so the app offers it from the first screen.
enum AppLang {
  en('English'),
  sw('Kiswahili');

  const AppLang(this.label);
  final String label;
}

/// The current language. MaterialApp listens to this and rebuilds when it changes.
final appLang = ValueNotifier<AppLang>(AppLang.en);

/// Translates an English UI string. English is the key, so untranslated text still reads correctly.
String tr(String en) => appLang.value == AppLang.sw ? (_sw[en] ?? en) : en;

const _sw = <String, String>{
  // Navigation and shell
  'Home': 'Nyumbani',
  'Activity': 'Miamala',
  'Accounts': 'Akaunti',
  'Reports': 'Ripoti',
  'Activity inbox': 'Miamala mipya',
  'Language': 'Lugha',
  'Outlets & team': 'Matawi na timu',
  'Hide financial details': 'Ficha taarifa za fedha',
  'Show financial details': 'Onyesha taarifa za fedha',
  'Financial details hidden': 'Taarifa za fedha zimefichwa',
  'Show': 'Onyesha',
  'Account & device safety': 'Usalama wa akaunti na simu',
  'Preview controls': 'Vidhibiti vya majaribio',
  'Test mode · No real money moves': 'Hali ya majaribio · Hakuna pesa halisi inayohamishwa',
  'No network · Transactions paused': 'Hakuna mtandao · Miamala imesimamishwa',

  // Welcome
  'Step': 'Hatua',
  'of': 'kati ya',
  'Workspace': 'Eneo la kazi',
  'Welcome to SurePesa': 'Karibu SurePesa',
  'Choose how you work.': 'Chagua unavyofanya kazi.',
  'I run a business': 'Nina biashara',
  'I am a Wakala': 'Mimi ni Wakala',
  'I do both': 'Nafanya vyote viwili',
  'Accept payments, collections and settlement records': 'Pokea malipo, makusanyo na kumbukumbu za malipo',
  'Cash services, bills, float and agency operations': 'Huduma za pesa taslimu, bili, floti na shughuli za uwakala',
  'Two separate workspaces in one app': 'Maeneo mawili ya kazi ndani ya app moja',
  'Continue': 'Endelea',
  'Open workspace': 'Fungua eneo la kazi',
  'Apply or connect': 'Omba au unganisha',
  'Connect one account': 'Unganisha akaunti moja',
  'Other providers': 'Watoa huduma wengine',
  'Wakala connected': 'Wakala ameunganishwa',
  'Business connected': 'Biashara imeunganishwa',

  // Home
  'Quick services': 'Huduma za haraka',
  'Accept payments': 'Pokea malipo',
  'Provider accounts': 'Akaunti za watoa huduma',
  'Receiving accounts': 'Akaunti za kupokea',
  'Recent activity': 'Miamala ya karibuni',
  'Provider activity': 'Miamala ya mtoa huduma',
  'See all': 'Ona yote',
  'Manage': 'Simamia',
  'Connect': 'Unganisha',
  'No activity yet.': 'Bado hakuna miamala.',
  'Total electronic float': 'Jumla ya floti',
  'Available float': 'Floti iliyopo',
  'Physical cash': 'Pesa taslimu',
  'Confirmed collections': 'Makusanyo yaliyothibitishwa',
  'Low float': 'Floti imepungua',
  'Float breakdown': 'Mgawanyo wa floti',
  'All accounts': 'Akaunti zote',
  'Electronic float': 'Floti',
  'Independent provider balances · not pooled funds.': 'Salio la kila mtoa huduma ni tofauti · halijachanganywa.',

  // Services
  'Cash in': 'Weka pesa',
  'Cash out': 'Toa pesa',
  'Send money': 'Tuma pesa',
  'Electricity': 'Umeme (LUKU)',
  'School fees': 'Ada ya shule',
  'Bill payment': 'Lipa bili',
  'Airtime': 'Muda wa maongezi',
  'Get float': 'Ongeza floti',
  'Accept payment': 'Pokea malipo',
  'QR payment': 'Malipo ya QR',
  'External collection': 'Makusanyo ya nje',

  // Activity and statuses
  'Open only': 'Zilizo wazi tu',
  'No matching records.': 'Hakuna kumbukumbu zinazolingana.',
  'Awaiting customer': 'Inamsubiri mteja',
  'Awaiting provider confirmation': 'Inasubiri uthibitisho wa mtoa huduma',
  'Confirmed · cash not handed over yet': 'Imethibitishwa · pesa taslimu bado haijakabidhiwa',
  'Completed': 'Imekamilika',
  'Failed': 'Imeshindikana',
  'Open': 'Wazi',
  'Receipt': 'Risiti',
  'Record cash handover': 'Rekodi makabidhiano ya pesa taslimu',
  'Awaiting settlement': 'Inasubiri kulipwa',
  'Settled': 'Imelipwa',
  'Refunded': 'Imerejeshwa',

  // Accounts
  'My accounts': 'Akaunti zangu',
  'Add': 'Ongeza',
  'Apply for agency': 'Omba uwakala',
  'Available providers': 'Watoa huduma waliopo',
  'Disconnect': 'Tenganisha',
  'Register': 'Sajili',
  'Restore': 'Rejesha',
  'Low-float alert': 'Tahadhari ya floti ndogo',
  'Alert me when float falls below': 'Nijulishe floti ikishuka chini ya',
  'Save': 'Hifadhi',
  'Cancel': 'Ghairi',

  // Reports and day summary
  'Overview': 'Muhtasari',
  'Transaction volume': 'Thamani ya miamala',
  'Commission reports': 'Ripoti za kamisheni',
  'Today at a glance': 'Leo kwa ufupi',
  'Accounts below their alert level': 'Akaunti zilizo chini ya kiwango cha tahadhari',
  'Needs your action': 'Inahitaji hatua yako',
  'All clear': 'Hakuna kinachosubiri',
  'Cash counted': 'Pesa iliyohesabiwa',
  'Not counted yet today': 'Bado haijahesabiwa leo',
  'Difference': 'Tofauti',
};
