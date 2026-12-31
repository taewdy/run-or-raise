// Website analytics only. The Mac app and VS Code extension don't load this file.
const measurementId = 'G-MK4B7V0CE9' // GA4 web stream ID. Analytics stays off while this is empty.

if (/^G-[A-Z0-9]+$/.test(measurementId) && location.hostname === 'runorraise.msxsoftware.com') {
  window.dataLayer = window.dataLayer || []
  // Google's tag requires the arguments object, not an array.
  window.gtag = function () { window.dataLayer.push(arguments) }

  const ads = {ad_storage: 'denied', ad_user_data: 'denied', ad_personalization: 'denied'}
  gtag('consent', 'default', {...ads, analytics_storage: 'granted'})
  // No analytics cookies in the EEA, UK or Switzerland, where they need opt-in consent.
  gtag('consent', 'default', {
    ...ads,
    analytics_storage: 'denied',
    region: ['AT', 'BE', 'BG', 'HR', 'CY', 'CZ', 'DK', 'EE', 'FI', 'FR', 'DE', 'GR', 'HU', 'IE', 'IT', 'LV',
      'LT', 'LU', 'MT', 'NL', 'PL', 'PT', 'RO', 'SK', 'SI', 'ES', 'SE', 'IS', 'LI', 'NO', 'GB', 'CH']
  })
  gtag('js', new Date())
  gtag('config', measurementId, {allow_google_signals: false, allow_ad_personalization_signals: false})

  // A separate name avoids double counting GA's automatic file_download event for the ZIP.
  document.addEventListener('click', event => {
    const link = event.target.closest('a[download]')
    if (!link) return
    const file = new URL(link.href).pathname.split('/').pop()
    gtag('event', 'app_download', {
      file_name: file,
      product: file.endsWith('.vsix') ? 'vscode_extension' : 'mac_app'
    })
  })

  const script = document.createElement('script')
  script.async = true
  script.src = 'https://www.googletagmanager.com/gtag/js?id=' + measurementId
  document.head.append(script)
}
