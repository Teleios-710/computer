$ErrorActionPreference = 'Stop'
$root = (Get-Location).Path
$sourceHtml = Join-Path $root 'index.html'
$html = Get-Content -Raw -Encoding UTF8 $sourceHtml
$inline = [regex]::Match($html, '<script>(.*?)</script>', [System.Text.RegularExpressions.RegexOptions]::Singleline)
if (-not $inline.Success) { throw '인라인 script 태그를 찾을 수 없습니다.' }
$js = $inline.Groups[1].Value.Trim()
$js += @'

async function checkSupabaseConnection() {
  try {
    const { count, error } = await db
      .from('shop_products')
      .select('*', { count: 'exact', head: true });

    if (error) {
      console.error(error.message);
      return;
    }

    console.log(`연결 성공: 상품 ${count ?? 0}개`);
  } catch (error) {
    console.error(error?.message ?? error);
  }
}

checkSupabaseConnection();
'@
Set-Content -Path (Join-Path $root 'script.js') -Value $js -Encoding UTF8

$dbJs = @'
const SUPABASE_URL = 'https://jvyyreadaruallhpmopd.supabase.co';
const SUPABASE_PUBLISHABLE_KEY = 'sb_publishable_GXzeXl8s-vxXTUuSyVuUjA_hGwh_Fn7';

const db = window.supabase.createClient(SUPABASE_URL, SUPABASE_PUBLISHABLE_KEY);
'@
Set-Content -Path (Join-Path $root 'db.js') -Value $dbJs -Encoding UTF8

$html = $html.Remove($inline.Index, $inline.Length)
$html = $html.Replace('</body>', '<script src="https://cdn.jsdelivr.net/npm/@supabase/supabase-js@2" defer></script>' + "`n" + '<script src="./db.js" defer></script>' + "`n" + '<script src="./script.js" defer></script>' + "`n</body>")
Set-Content -Path $sourceHtml -Value $html -Encoding UTF8

$outputHtmlPath = Join-Path $root 'outputs\index.html'
$outputHtml = $html.Replace('src="./db.js"', 'src="../db.js"').Replace('src="./script.js"', 'src="../script.js"')
Set-Content -Path $outputHtmlPath -Value $outputHtml -Encoding UTF8
