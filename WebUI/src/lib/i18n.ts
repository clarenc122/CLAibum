export type AppLanguage = 'zh' | 'en'

export function t(lang: AppLanguage, zh: string, en: string): string {
  return lang === 'en' ? en : zh
}
