$ErrorActionPreference = 'Stop'
$root = (Get-Location).Path
$htmlPath = Join-Path $root 'index.html'
$html = Get-Content -Raw -Encoding UTF8 $htmlPath
$html = $html.Replace('<button class="login-btn" id="loginOpen">로그인</button>', '<div class="auth-menu" id="authMenu"><button class="login-btn" id="loginOpen">로그인 · 회원가입</button></div>')
$html = $html.Replace('<div class="form-row"><label>이름</label><input required placeholder="이름을 입력해 주세요"></div>', '<div class="form-row"><label>이름</label><input id="signupName" required autocomplete="name" placeholder="이름을 입력해 주세요"></div><div class="form-row"><label>연락처</label><input id="signupPhone" type="tel" required autocomplete="tel" placeholder="010-0000-0000"></div>')
$html = $html.Replace('<input type="password" minlength="8" required placeholder="8자 이상 입력해 주세요">', '<input id="signupPassword" type="password" minlength="6" required autocomplete="new-password" placeholder="6자 이상 입력해 주세요">')
$html = $html.Replace('가입 즉시 3,000 포인트를 드려요.', '가입 즉시 3,000 포인트를 드려요. 비밀번호는 6자 이상 입력해 주세요.')
$html = $html.Replace('<input type="email" required placeholder="가입한 이메일">', '<input id="loginEmail" type="email" required autocomplete="email" placeholder="가입한 이메일">')
$html = $html.Replace('<input type="password" required placeholder="비밀번호">', '<input id="loginPassword" type="password" required autocomplete="current-password" placeholder="비밀번호">')
$profileModal = @'
<div class="modal-backdrop" id="mypageModal"><div class="modal"><button class="close" onclick="closeModal('mypageModal')">×</button><h2>마이페이지</h2><p class="sub">회원 정보와 포인트를 확인하고 수정할 수 있어요.</p><form id="profileForm"><div class="form-row"><label for="profileName">이름</label><input id="profileName" required autocomplete="name"></div><div class="form-row"><label for="profileEmail">이메일</label><input id="profileEmail" type="email" readonly></div><div class="form-row"><label for="profilePhone">연락처</label><input id="profilePhone" type="tel" autocomplete="tel"></div><div class="profile-facts"><div><span>등급</span><strong id="profileGrade">-</strong></div><div><span>보유 포인트</span><strong id="profilePoints">0P</strong></div></div><button class="primary full">이름·연락처 저장</button></form></div></div>
'@
$html = $html.Replace('<div class="modal-backdrop" id="checkoutModal">', $profileModal + "`n" + '<div class="modal-backdrop" id="checkoutModal">')
$html = $html.Replace('</head>', '<style>.auth-menu{display:flex;align-items:center;gap:7px;white-space:nowrap;font-size:11px}.auth-menu .auth-link{border:0;background:transparent;color:var(--navy);font-size:11px;font-weight:700;padding:5px}.auth-menu .auth-separator{color:var(--muted)}.profile-facts{display:grid;grid-template-columns:1fr 1fr;gap:10px;margin:15px 0}.profile-facts div{padding:14px;background:var(--pale);border-radius:8px}.profile-facts span{display:block;font-size:10px;color:var(--muted);margin-bottom:7px}.profile-facts strong{font-size:14px}.reader p{color:#373b45}@media(max-width:650px){.auth-menu{gap:4px;font-size:10px}.auth-menu .auth-link{font-size:10px;padding:4px}}</style></head>')
Set-Content -Path $htmlPath -Value $html -Encoding UTF8

$jsPath = Join-Path $root 'script.js'
$js = Get-Content -Raw -Encoding UTF8 $jsPath
$authBlock = @'
function openModal(id){document.getElementById(id).classList.add('open')}
function closeModal(id){document.getElementById(id).classList.remove('open')}
let currentUser=null,currentProfile=null;
function escapeHtml(value){return String(value??'').replace(/[&<>"']/g,ch=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[ch]))}
function displayName(){return currentProfile?.name||currentUser?.user_metadata?.name||currentUser?.email?.split('@')[0]||'회원'}
function showAuthMenu(){
  const menu=document.getElementById('authMenu');
  if(!menu)return;
  if(!currentUser){menu.innerHTML='<button class="login-btn" id="loginOpen">로그인 · 회원가입</button>';document.getElementById('loginOpen').onclick=()=>openModal('loginModal');return}
  menu.innerHTML=`<button class="auth-link" id="mypageOpen">${escapeHtml(displayName())} 님</button><span class="auth-separator">·</span><button class="auth-link" id="logoutOpen">로그아웃</button>`;
  document.getElementById('mypageOpen').onclick=openMyPage;
  document.getElementById('logoutOpen').onclick=logout;
}
function authErrorMessage(error){
  const message=String(error?.message||'').toLowerCase();
  if(message.includes('already registered')||message.includes('already been registered'))return '이미 가입된 이메일입니다. 로그인해 주세요.';
  if(message.includes('invalid login credentials')||message.includes('invalid_credentials'))return '이메일 또는 비밀번호가 올바르지 않습니다.';
  if(message.includes('email not confirmed'))return '이메일 인증을 완료한 뒤 로그인해 주세요.';
  if(message.includes('password')&&(message.includes('weak')||message.includes('short')||message.includes('at least')))return '비밀번호는 6자 이상 입력해 주세요.';
  return '요청을 처리하지 못했습니다. 입력 내용을 확인하고 다시 시도해 주세요.';
}
async function loadProfile(user){
  const {data,error}=await db.from('shop_profiles').select('id,email,name,phone,grade,points,role,created_at').eq('id',user.id).maybeSingle();
  if(error)throw error;
  currentProfile=data;
  member=true;
  points=Number(data?.points??0);
  showAuthMenu();
  return data;
}
async function initializeAuth(){
  try{
    const {data,error}=await db.auth.getSession();
    if(error)throw error;
    currentUser=data.session?.user??null;
    member=Boolean(currentUser);
    if(currentUser){try{await loadProfile(currentUser)}catch(error){console.error(error.message);showAuthMenu()}}
    else{currentProfile=null;points=0;showAuthMenu()}
  }catch(error){console.error(error.message);currentUser=null;currentProfile=null;member=false;points=0;showAuthMenu()}
}
async function openMyPage(){
  try{
    const {data,error}=await db.auth.getSession();
    if(error)throw error;
    const user=data.session?.user;
    if(!user){closeModal('mypageModal');toast('마이페이지는 로그인 후 이용할 수 있어요.');openModal('loginModal');return}
    currentUser=user;
    const profile=await loadProfile(user);
    if(!profile){toast('회원 정보를 찾을 수 없습니다. 잠시 후 다시 시도해 주세요.');return}
    document.getElementById('profileName').value=profile.name??'';
    document.getElementById('profileEmail').value=profile.email??user.email??'';
    document.getElementById('profilePhone').value=profile.phone??'';
    const gradeNames={WELCOME:'스타터',SILVER:'빌더',GOLD:'퍼포머',VIP:'마스터'};
    document.getElementById('profileGrade').textContent=gradeNames[profile.grade]??profile.grade??'-';
    document.getElementById('profilePoints').textContent=`${Number(profile.points??0).toLocaleString()}P`;
    openModal('mypageModal');
  }catch(error){toast(`회원 정보를 불러오지 못했습니다: ${error.message}`)}
}
async function logout(){
  const {error}=await db.auth.signOut();
  if(error){toast(authErrorMessage(error));return}
  currentUser=null;currentProfile=null;member=false;points=0;showAuthMenu();closeModal('mypageModal');toast('로그아웃했습니다.');
}
document.getElementById('loginOpen').onclick=()=>openModal('loginModal');
document.querySelectorAll('.modal-backdrop').forEach(x=>x.addEventListener('click',e=>{if(e.target===x)x.classList.remove('open')}));
document.getElementById('signupForm').addEventListener('submit',async e=>{
  e.preventDefault();
  const name=document.getElementById('signupName').value.trim();
  const phone=document.getElementById('signupPhone').value.trim();
  const email=e.currentTarget.querySelector('input[type="email"]').value.trim();
  const password=document.getElementById('signupPassword').value;
  if(password.length<6){toast('비밀번호는 6자 이상 입력해 주세요.');return}
  const {data,error}=await db.auth.signUp({email,password,options:{data:{name,phone}}});
  if(error){toast(authErrorMessage(error));return}
  closeModal('signupModal');
  if(data.session&&data.user){currentUser=data.user;try{await loadProfile(data.user)}catch(profileError){console.error(profileError.message);showAuthMenu()}toast('가입이 완료됐어요. 환영합니다!')}
  else toast('가입 확인 메일을 확인해 이메일 인증을 완료해 주세요.');
});
document.getElementById('loginForm').addEventListener('submit',async e=>{
  e.preventDefault();
  const email=document.getElementById('loginEmail').value.trim();
  const password=document.getElementById('loginPassword').value;
  const {data,error}=await db.auth.signInWithPassword({email,password});
  if(error){toast(authErrorMessage(error));return}
  currentUser=data.user;
  try{await loadProfile(data.user)}catch(profileError){console.error(profileError.message);showAuthMenu()}
  closeModal('loginModal');toast('로그인했습니다. 환영합니다!');
});
document.getElementById('profileForm').addEventListener('submit',async e=>{
  e.preventDefault();
  if(!currentUser){closeModal('mypageModal');openModal('loginModal');return}
  const name=document.getElementById('profileName').value.trim();
  const phone=document.getElementById('profilePhone').value.trim();
  const {error}=await db.from('shop_profiles').update({name,phone}).eq('id',currentUser.id);
  if(error){toast(`회원 정보 저장에 실패했습니다: ${error.message}`);return}
  currentProfile={...currentProfile,name,phone};
  showAuthMenu();
  toast('이름과 연락처를 저장했습니다.');
});
'@
$js = [regex]::Replace($js, 'function openModal\(id\).*?(?=\r?\nfunction addCart)', [System.Text.RegularExpressions.MatchEvaluator]{param($m) $authBlock}, [System.Text.RegularExpressions.RegexOptions]::Singleline)
$js = $js.Replace('checkSupabaseConnection();', 'checkSupabaseConnection();' + "`n" + 'initializeAuth();')
Set-Content -Path $jsPath -Value $js -Encoding UTF8

Copy-Item -Path $htmlPath -Destination (Join-Path $root 'outputs\index.html') -Force
Copy-Item -Path $jsPath -Destination (Join-Path $root 'outputs\script.js') -Force
Copy-Item -Path (Join-Path $root 'db.js') -Destination (Join-Path $root 'outputs\db.js') -Force
