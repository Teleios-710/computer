$ErrorActionPreference='Stop'
$path='index.html'
$html=Get-Content -Raw -Encoding UTF8 $path
$styleStart=$html.IndexOf('<style>')
$headEnd=$html.IndexOf('</head>')
$overrideStart=$html.IndexOf('.hero h1 em{color:#d0d0d0}')
if($styleStart -lt 0 -or $headEnd -lt 0 -or $overrideStart -lt 0){throw '스타일 영역을 찾지 못했습니다.'}
$baseCss=$html.Substring($styleStart+7,$overrideStart-($styleStart+7))
$extraCss=@'
.hero h1 em{color:#d0d0d0}.eyebrow,.kicker{color:#b8b8b8}.hero-image:after{background:linear-gradient(90deg,#090909 0%,#090909c9 20%,#09090920 72%,#09090920)}.hero-box{background:#090909}.primary,.logo-mark,.badge{background:#111}.primary:hover{background:#333}.banner:after{content:"TECH";color:#e7e7e7}.cover{background-size:cover;background-position:center}.cover-art{display:none}.tag{color:#111}.text-link,.points,.benefit-icon{color:#111}.stars,.discount{color:#555}.digital{background:#f5f5f5}.membership{background:#111}.tier.featured{background:#303030;border-color:#555}.step b{color:#111}.section-head .kicker{color:#333}.tab.active{background:#111;border-color:#111}.newsletter{background:#f4f4f4}.footer{background:#101010}
.auth-menu{display:flex;align-items:center;gap:7px;white-space:nowrap;font-size:11px}.auth-menu .auth-link{border:0;background:transparent;color:var(--navy);font-size:11px;font-weight:700;padding:5px}.auth-menu .auth-separator{color:var(--muted)}.profile-facts{display:grid;grid-template-columns:1fr 1fr;gap:10px;margin:15px 0}.profile-facts div{padding:14px;background:var(--pale);border-radius:8px}.profile-facts span{display:block;font-size:10px;color:var(--muted);margin-bottom:7px}.profile-facts strong{font-size:14px}.reader p{color:#373b45}
.product-image{width:100%;height:100%;object-fit:cover;display:block}.cover .product-image{position:absolute;inset:0}.cover .tag,.cover .like{z-index:2}.product-add{width:100%;margin-top:11px;padding:10px}.product-add:disabled,.primary:disabled{opacity:.55;cursor:not-allowed;background:#555}.sold-out,.detail-stock.sold-out{color:#555!important;font-weight:800}.product-detail{display:grid;grid-template-columns:minmax(0,1fr) minmax(0,1fr);gap:28px;align-items:center}.detail-image{width:100%;height:300px;object-fit:cover;border-radius:8px}.detail-copy h3{font-size:22px;line-height:1.45}.detail-price{font-size:20px;font-weight:800}.detail-stock{color:#777;font-size:12px}
@media(max-width:650px){.auth-menu{gap:4px;font-size:10px}.auth-menu .auth-link{font-size:10px;padding:4px}.product-detail{grid-template-columns:1fr;gap:16px}.detail-image{height:220px}}
'@
$head='<style>'+$baseCss+$extraCss+'</style></head>'
$html=$html.Substring(0,$styleStart)+$head+$html.Substring($headEnd+7)
Set-Content -Path $path -Value $html -Encoding UTF8
Copy-Item index.html outputs\index.html -Force
