$ErrorActionPreference = 'Stop'
$root = (Get-Location).Path
$jsPath = Join-Path $root 'script.js'
$js = Get-Content -Raw -Encoding UTF8 $jsPath
$js = [regex]::Replace($js, 'const products=\[.*?\];\r?\n(?=const slides=)', '', [System.Text.RegularExpressions.RegexOptions]::Singleline)

$productBlock = @'
let selectedCategory='',searchTerm='',cart=[],points=0,member=false,slideIndex=0,productRequest=0,checkoutSubtotal=0,checkoutShipping=0;
const won=n=>new Intl.NumberFormat('ko-KR').format(Number(n)||0)+'원';
const productColumns='id,name,category,price,stock,image_url,is_active,created_at';
const fallbackProductImage='img/feature-reader.jpg';
async function loadCategories(){
  const {data,error}=await db.from('shop_products').select('category').eq('is_active',true).order('id',{ascending:true});
  if(error){console.error(error.message);return}
  const categories=[...new Set((data||[]).map(row=>row.category).filter(Boolean))];
  const tabs=document.getElementById('categoryTabs');
  tabs.innerHTML='<button class="tab active" data-category="">전체</button>'+categories.map(category=>`<button class="tab" data-category="${escapeHtml(category)}">${escapeHtml(category)}</button>`).join('');
  tabs.querySelectorAll('[data-category]').forEach(button=>button.addEventListener('click',()=>{
    selectedCategory=button.dataset.category||'';
    tabs.querySelectorAll('.tab').forEach(tab=>tab.classList.toggle('active',tab===button));
    renderProducts();
  }));
}
function renderProductCard(product){
  const soldOut=Number(product.stock)===0;
  const image=product.image_url&&String(product.image_url).trim()?String(product.image_url).trim():fallbackProductImage;
  return `<article class="book-card">
    <div class="cover" data-detail-id="${escapeHtml(product.id)}">
      <span class="tag">${escapeHtml(product.category||'상품')}</span>
      <button class="like" type="button" aria-label="관심 상품">♡</button>
      <img class="product-image" src="${escapeHtml(image)}" alt="${escapeHtml(product.name)}" onerror="this.onerror=null;this.src='${fallbackProductImage}'">
    </div>
    <div class="book-meta">${escapeHtml(product.category||'기타')}</div>
    <div class="book-title">${escapeHtml(product.name)}</div>
    <div class="price-row"><span class="price">${won(product.price)}</span></div>
    <div class="points ${soldOut?'sold-out':''}">${soldOut?'품절':`재고 ${Number(product.stock)||0}개`}</div>
    <button class="primary product-add" type="button" data-add-id="${escapeHtml(product.id)}" ${soldOut?'disabled':''}>${soldOut?'품절':'장바구니 담기'}</button>
  </article>`;
}
async function renderProducts(){
  const requestId=++productRequest;
  const grid=document.getElementById('bookGrid');
  grid.innerHTML='<div class="empty">불러오는 중</div>';
  let request=db.from('shop_products').select(productColumns).eq('is_active',true).order('id',{ascending:true});
  if(selectedCategory)request=request.eq('category',selectedCategory);
  if(searchTerm.trim())request=request.ilike('name',`%${searchTerm.trim()}%`);
  const {data,error}=await request;
  if(requestId!==productRequest)return;
  if(error){console.error(error.message);grid.innerHTML='<div class="empty">상품을 불러오지 못했습니다. 잠시 후 다시 시도해 주세요.</div>';return}
  if(!data||data.length===0){grid.innerHTML='<div class="empty">상품이 없습니다</div>';return}
  grid.innerHTML=data.map(renderProductCard).join('');
  grid.querySelectorAll('[data-detail-id]').forEach(card=>card.addEventListener('click',()=>preview(card.dataset.detailId)));
  grid.querySelectorAll('.like').forEach(button=>button.addEventListener('click',event=>{event.stopPropagation();button.classList.toggle('on');button.textContent=button.classList.contains('on')?'♥':'♡'}));
  grid.querySelectorAll('[data-add-id]').forEach(button=>button.addEventListener('click',event=>{event.stopPropagation();addCart(button.dataset.addId)}));
}
let searchTimer;
document.getElementById('searchInput').addEventListener('input',event=>{
  searchTerm=event.target.value;
  clearTimeout(searchTimer);
  searchTimer=setTimeout(renderProducts,250);
});
'@
$js = [regex]::Replace($js, "let filter='all'.*?(?=function slideTo)", [System.Text.RegularExpressions.MatchEvaluator]{param($m) $productBlock + "`n"}, [System.Text.RegularExpressions.RegexOptions]::Singleline)

$cartBlock = @'
function addCart(id){cart.push(id);renderCart();toast('장바구니에 담았어요.')}
async function renderCart(){
  document.getElementById('cartCount').textContent=cart.length;
  document.getElementById('drawerCount').textContent=cart.length;
  if(!cart.length){document.getElementById('cartItems').innerHTML='<p style="text-align:center;color:#8990a0;padding:60px 0;font-size:12px">장바구니가 비어 있어요.</p>';document.getElementById('cartBottom').innerHTML='';return}
  document.getElementById('cartItems').innerHTML='<p style="text-align:center;color:#8990a0;padding:30px 0;font-size:12px">불러오는 중</p>';
  const {data,error}=await db.from('shop_products').select(productColumns).in('id',cart).eq('is_active',true);
  if(error){console.error(error.message);document.getElementById('cartItems').innerHTML='<p class="empty">장바구니 상품을 불러오지 못했습니다.</p>';return}
  const byId=new Map((data||[]).map(product=>[String(product.id),product]));
  document.getElementById('cartItems').innerHTML=cart.map((id,index)=>{
    const product=byId.get(String(id));
    if(!product)return `<div class="cart-row"><div><strong>상품 정보를 찾을 수 없습니다.</strong></div><button class="remove" onclick="removeCart(${index})">×</button></div>`;
    const image=product.image_url&&String(product.image_url).trim()?String(product.image_url).trim():fallbackProductImage;
    return `<div class="cart-row"><img class="mini-cover" src="${escapeHtml(image)}" alt="${escapeHtml(product.name)}" onerror="this.onerror=null;this.src='${fallbackProductImage}'"><div><strong>${escapeHtml(product.name)}</strong><small>${won(product.price)} · ${Number(product.stock)===0?'품절':`재고 ${Number(product.stock)||0}개`}</small></div><button class="remove" onclick="removeCart(${index})">×</button></div>`;
  }).join('');
  const subtotal=cart.reduce((sum,id)=>sum+(Number(byId.get(String(id))?.price)||0),0);
  document.getElementById('cartBottom').innerHTML=`<div class="drawer-total"><span>총 상품 금액</span><b>${won(subtotal)}</b></div><button class="primary full" onclick="checkout()">주문하기</button>`;
}
function removeCart(index){cart.splice(index,1);renderCart()}
document.getElementById('cartOpen').onclick=()=>{renderCart();document.getElementById('cartDrawer').classList.add('open')};
function closeCart(){document.getElementById('cartDrawer').classList.remove('open')}
document.getElementById('cartDrawer').addEventListener('click',event=>{if(event.target.id==='cartDrawer')closeCart()});
'@
$js = [regex]::Replace($js, 'function addCart\(id\).*?(?=function checkout\(\))', [System.Text.RegularExpressions.MatchEvaluator]{param($m) $cartBlock + "`n"}, [System.Text.RegularExpressions.RegexOptions]::Singleline)

$checkoutBlock = @'
async function checkout(){
  closeCart();
  if(!cart.length)return;
  document.getElementById('checkoutItems').innerHTML='<p class="empty">불러오는 중</p>';
  openModal('checkoutModal');
  const {data,error}=await db.from('shop_products').select(productColumns).in('id',cart).eq('is_active',true);
  if(error){console.error(error.message);document.getElementById('checkoutItems').innerHTML='<p class="empty">상품을 불러오지 못했습니다.</p>';return}
  const byId=new Map((data||[]).map(product=>[String(product.id),product]));
  checkoutSubtotal=cart.reduce((sum,id)=>sum+(Number(byId.get(String(id))?.price)||0),0);
  checkoutShipping=checkoutSubtotal>=50000?0:3000;
  document.getElementById('checkoutItems').innerHTML=cart.map(id=>{
    const product=byId.get(String(id));
    return product?`<div class="checkout-item"><span>${escapeHtml(product.name)} <small>${escapeHtml(product.category||'상품')}</small></span><b>${won(product.price)}</b></div>`:'';
  }).join('');
  document.getElementById('subtotal').textContent=won(checkoutSubtotal);
  document.getElementById('shipping').textContent=checkoutShipping?won(checkoutShipping):'무료';
  document.getElementById('availablePoints').textContent=`(보유 ${points.toLocaleString()}P)`;
  document.getElementById('usePoints').value=0;
  updateTotal();
}
function updateTotal(){
  const used=Math.min(Number(document.getElementById('usePoints').value)||0,points,checkoutSubtotal+checkoutShipping);
  document.getElementById('total').textContent=won(Math.max(0,checkoutSubtotal+checkoutShipping-used));
}
document.getElementById('usePoints').addEventListener('input',updateTotal);
function useAllPoints(){document.getElementById('usePoints').value=Math.min(points,checkoutSubtotal);updateTotal()}
function placeOrder(){
  if(!member){closeModal('checkoutModal');openModal('loginModal');toast('주문을 완료하려면 로그인해 주세요.');return}
  const used=Math.min(Number(document.getElementById('usePoints').value)||0,points,checkoutSubtotal);
  const earned=Math.floor(checkoutSubtotal*.03);
  points=points-used+earned;
  cart=[];checkoutSubtotal=0;checkoutShipping=0;renderCart();closeModal('checkoutModal');toast(`주문 완료! ${earned.toLocaleString()}P 적립`);
}
'@
$js = [regex]::Replace($js, 'function checkout\(\).*?(?=function preview\(id\))', [System.Text.RegularExpressions.MatchEvaluator]{param($m) $checkoutBlock + "`n"}, [System.Text.RegularExpressions.RegexOptions]::Singleline)

$detailBlock = @'
let activeDetailId=null;
async function preview(id){
  activeDetailId=id;
  document.getElementById('readerTitle').textContent='불러오는 중';
  document.getElementById('detailCategory').textContent='';
  document.getElementById('detailPrice').textContent='';
  document.getElementById('detailStock').textContent='';
  document.getElementById('detailImage').src=fallbackProductImage;
  const button=document.getElementById('detailAddButton');button.disabled=true;button.textContent='불러오는 중';
  openModal('readerModal');
  const {data,error}=await db.from('shop_products').select(productColumns).eq('id',id).eq('is_active',true).single();
  if(error){console.error(error.message);document.getElementById('readerTitle').textContent='상품을 찾을 수 없습니다';button.textContent='상품을 찾을 수 없습니다';return}
  document.getElementById('readerTitle').textContent=data.name;
  document.getElementById('detailCategory').textContent=data.category||'상품';
  document.getElementById('detailPrice').textContent=won(data.price);
  const soldOut=Number(data.stock)===0;
  document.getElementById('detailStock').textContent=soldOut?'품절':`재고 ${Number(data.stock)||0}개`;
  document.getElementById('detailStock').classList.toggle('sold-out',soldOut);
  document.getElementById('detailImage').src=data.image_url&&String(data.image_url).trim()?data.image_url:fallbackProductImage;
  button.disabled=soldOut;button.textContent=soldOut?'품절':'장바구니 담기';
  button.onclick=()=>{addCart(data.id);closeModal('readerModal')};
}
'@
$js = [regex]::Replace($js, 'function preview\(id\).*?(?=let toastTimer)', [System.Text.RegularExpressions.MatchEvaluator]{param($m) $detailBlock + "`n"}, [System.Text.RegularExpressions.RegexOptions]::Singleline)
$js = $js.Replace('renderBooks();', 'loadCategories();renderProducts();')
Set-Content -Path $jsPath -Value $js -Encoding UTF8

$htmlPath = Join-Path $root 'index.html'
$html = Get-Content -Raw -Encoding UTF8 $htmlPath
$html = [regex]::Replace($html, '<div class="tabs"><button class="tab active" data-filter="all">.*?</div><div class="books" id="bookGrid">', '<div class="tabs" id="categoryTabs"><button class="tab active" data-category="">전체</button></div><div class="books" id="bookGrid">', [System.Text.RegularExpressions.RegexOptions]::Singleline)
$html = [regex]::Replace($html, '<div class="modal-backdrop" id="readerModal">.*?</div></div>\r?\n<div class="cart-drawer"', @'
<div class="modal-backdrop" id="readerModal"><div class="modal wide"><button class="close" onclick="closeModal('readerModal')">×</button><div class="reader product-detail"><img id="detailImage" class="detail-image" src="img/feature-reader.jpg" alt="상품 이미지"><div class="detail-copy"><div id="detailCategory" class="kicker"></div><h3 id="readerTitle">불러오는 중</h3><p id="detailPrice" class="detail-price"></p><p id="detailStock" class="detail-stock"></p></div></div><button id="detailAddButton" class="primary full" disabled>불러오는 중</button></div></div>
<div class="cart-drawer"
'@, [System.Text.RegularExpressions.RegexOptions]::Singleline)
$html = $html.Replace('</head>', '<style>.product-image{width:100%;height:100%;object-fit:cover;display:block}.cover .product-image{position:absolute;inset:0}.cover .tag,.cover .like{z-index:2}.product-add{width:100%;margin-top:11px;padding:10px}.product-add:disabled,.primary:disabled{opacity:.55;cursor:not-allowed;background:#555}.sold-out,.detail-stock.sold-out{color:#555!important;font-weight:800}.product-detail{display:grid;grid-template-columns:minmax(0,1fr) minmax(0,1fr);gap:28px;align-items:center}.detail-image{width:100%;height:300px;object-fit:cover;border-radius:8px}.detail-copy h3{font-size:22px;line-height:1.45}.detail-price{font-size:20px;font-weight:800}.detail-stock{color:#777;font-size:12px}@media(max-width:650px){.product-detail{grid-template-columns:1fr;gap:16px}.detail-image{height:220px}}</style></head>')
Set-Content -Path $htmlPath -Value $html -Encoding UTF8
Copy-Item -Path $jsPath -Destination (Join-Path $root 'outputs\script.js') -Force
Copy-Item -Path $htmlPath -Destination (Join-Path $root 'outputs\index.html') -Force
