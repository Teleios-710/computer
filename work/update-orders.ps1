$ErrorActionPreference='Stop'
$root=(Get-Location).Path
$jsPath=Join-Path $root 'script.js'
$js=Get-Content -Raw -Encoding UTF8 $jsPath

$checkoutBlock=@'
function orderLinesFromCart(products){
  const quantities=new Map();
  cart.forEach(id=>{const key=String(id);const row=quantities.get(key);quantities.set(key,{productId:id,qty:(row?.qty||0)+1})});
  const productById=new Map(products.map(product=>[String(product.id),product]));
  return [...quantities.values()].map(({productId,qty})=>({product:productById.get(String(productId)),productId,qty}));
}
function expectedPoints(total){
  const rate={WELCOME:.01,SILVER:.03,GOLD:.05,VIP:.07}[currentProfile?.grade]??.01;
  return Math.floor(total*rate);
}
async function checkout(){
  closeCart();
  if(!cart.length)return;
  document.getElementById('checkoutItems').innerHTML='<p class="empty">불러오는 중</p>';
  openModal('checkoutModal');
  const ids=[...new Set(cart.map(String))];
  const {data,error}=await db.from('shop_products').select(productColumns).in('id',ids).eq('is_active',true);
  if(error){document.getElementById('checkoutItems').innerHTML=`<p class="empty">상품을 불러오지 못했습니다: ${escapeHtml(error.message)}</p>`;return}
  const lines=orderLinesFromCart(data||[]);
  if(lines.some(line=>!line.product)){document.getElementById('checkoutItems').innerHTML='<p class="empty">장바구니 상품 중 판매 중인 상품을 찾지 못했습니다.</p>';return}
  checkoutSubtotal=lines.reduce((sum,line)=>sum+line.qty*Number(line.product.price),0);
  document.getElementById('checkoutItems').innerHTML=lines.map(line=>`<div class="checkout-item"><span>${escapeHtml(line.product.name)} <small>× ${line.qty}</small></span><b>${won(Number(line.product.price)*line.qty)}</b></div>`).join('');
  document.getElementById('subtotal').textContent=won(checkoutSubtotal);
  document.getElementById('expectedPoints').textContent=`적립 예정 ${expectedPoints(checkoutSubtotal).toLocaleString()}P`;
  document.getElementById('total').textContent=won(checkoutSubtotal);
}
async function placeOrder(){
  const button=document.getElementById('placeOrderButton');
  if(button){button.disabled=true;button.textContent='주문 저장 중'}
  try{
    const {data:sessionData,error:sessionError}=await db.auth.getSession();
    if(sessionError)throw sessionError;
    if(!sessionData.session?.user){closeModal('checkoutModal');openModal('loginModal');toast('결제를 체험하려면 먼저 로그인해 주세요.');return}
    if(!cart.length){toast('장바구니가 비어 있어요.');return}
    const ids=[...new Set(cart.map(String))];
    const {data:products,error:productsError}=await db.from('shop_products').select(productColumns).in('id',ids).eq('is_active',true);
    if(productsError)throw productsError;
    const lines=orderLinesFromCart(products||[]);
    if(lines.length===0||lines.some(line=>!line.product))throw new Error('장바구니 상품을 찾을 수 없습니다. 다시 담아 주세요.');
    const unavailable=lines.find(line=>Number(line.product.stock)<=0||Number(line.product.stock)<line.qty);
    if(unavailable)throw new Error(`${unavailable.product.name} 상품의 재고가 부족합니다.`);
    const orderItems=lines.map(line=>({productId:line.product.id,qty:line.qty,unitPrice:Number(line.product.price)}));
    const total=orderItems.reduce((sum,item)=>sum+item.qty*item.unitPrice,0);
    const detailTotal=orderItems.reduce((sum,item)=>sum+item.qty*item.unitPrice,0);
    if(detailTotal!==total)throw new Error('주문 금액 계산이 일치하지 않습니다.');
    const {data:order,error:orderError}=await db.from('shop_orders').insert({total}).select().single();
    if(orderError)throw orderError;
    const rows=orderItems.map(item=>({order_id:order.id,product_id:item.productId,qty:item.qty,unit_price:item.unitPrice}));
    const {error:itemsError}=await db.from('shop_order_items').insert(rows);
    if(itemsError)throw itemsError;
    cart=[];
    renderCart();
    closeModal('checkoutModal');
    document.getElementById('completedOrderId').textContent=String(order.id);
    document.getElementById('completedOrderTotal').textContent=won(total);
    document.getElementById('completedPoints').textContent=`적립 예정 ${expectedPoints(total).toLocaleString()}P`;
    openModal('orderCompleteModal');
  }catch(error){toast(`주문 저장에 실패했습니다: ${error.message}`)}
  finally{if(button){button.disabled=false;button.textContent='체험 결제'}}
}
'@
$js=[regex]::Replace($js,'async function checkout\(\).*?(?=async function preview\(id\))',[System.Text.RegularExpressions.MatchEvaluator]{param($m) $checkoutBlock+"`n"},[System.Text.RegularExpressions.RegexOptions]::Singleline)

$historyBlock=@'
async function loadOrderHistory(userId){
  const container=document.getElementById('orderHistory');
  container.innerHTML='<p class="empty">주문 내역을 불러오는 중</p>';
  const {data:orders,error:ordersError}=await db.from('shop_orders').select('id,total,status,created_at').eq('user_id',userId).order('created_at',{ascending:false});
  if(ordersError){container.innerHTML=`<p class="empty">주문 내역을 불러오지 못했습니다: ${escapeHtml(ordersError.message)}</p>`;return}
  if(!orders||orders.length===0){container.innerHTML='<p class="empty">아직 주문 내역이 없습니다.</p>';return}
  const orderIds=orders.map(order=>order.id);
  const {data:items,error:itemsError}=await db.from('shop_order_items').select('order_id,product_id,qty,unit_price').in('order_id',orderIds);
  if(itemsError){container.innerHTML=`<p class="empty">주문 상품을 불러오지 못했습니다: ${escapeHtml(itemsError.message)}</p>`;return}
  const productIds=[...new Set((items||[]).map(item=>String(item.product_id)))];
  let productsById=new Map();
  if(productIds.length){
    const {data:products,error:productsError}=await db.from('shop_products').select('id,name').in('id',productIds);
    if(productsError)console.error(productsError.message);
    productsById=new Map((products||[]).map(product=>[String(product.id),product.name]));
  }
  const itemsByOrder=new Map();
  (items||[]).forEach(item=>{const key=String(item.order_id);if(!itemsByOrder.has(key))itemsByOrder.set(key,[]);itemsByOrder.get(key).push(item)});
  container.innerHTML=orders.map(order=>{
    const date=new Intl.DateTimeFormat('ko-KR',{dateStyle:'medium',timeStyle:'short'}).format(new Date(order.created_at));
    const orderItems=itemsByOrder.get(String(order.id))||[];
    const names=orderItems.length?orderItems.map(item=>`<li>${escapeHtml(productsById.get(String(item.product_id))||`상품 #${item.product_id}`)} <span>× ${Number(item.qty)}</span></li>`).join(''):'<li>주문 상품 정보가 없습니다.</li>';
    return `<article class="order-card"><div class="order-heading"><strong>주문 번호 ${escapeHtml(order.id)}</strong><span>${escapeHtml(date)}</span></div><div class="order-total"><b>${won(order.total)}</b><span>${escapeHtml(order.status||'')}</span></div><ul>${names}</ul></article>`;
  }).join('');
}
'@
$js=$js.Replace("async function openMyPage(){",$historyBlock+"`nasync function openMyPage(){")
$js=$js.Replace("openModal('mypageModal');", "openModal('mypageModal');await loadOrderHistory(user.id);")
Set-Content -Path $jsPath -Value $js -Encoding UTF8

$htmlPath=Join-Path $root 'index.html'
$html=Get-Content -Raw -Encoding UTF8 $htmlPath
$oldSummary='<div class="checkout-summary"><div class="summary-line"><span>상품 금액</span><b id="subtotal">0원</b></div><div class="summary-line"><span>배송비</span><b id="shipping">0원</b></div><div class="form-row"><label>포인트 사용 <span id="availablePoints"></span></label><div class="point-use"><input type="number" id="usePoints" min="0" value="0"><button onclick="useAllPoints()" type="button">모두 사용</button></div></div><div class="summary-line total"><span>결제 예정 금액</span><b id="total">0원</b></div></div><button class="primary full" onclick="placeOrder()">결제하기</button><p class="modal-note">데모 쇼핑몰입니다. 실제 결제는 진행되지 않습니다.</p>'
$newSummary='<div class="checkout-summary"><div class="summary-line"><span>상품 합계</span><b id="subtotal">0원</b></div><div class="summary-line"><span>포인트</span><b id="expectedPoints">적립 예정 0P</b></div><div class="summary-line total"><span>주문 합계</span><b id="total">0원</b></div></div><button class="primary full" id="placeOrderButton" onclick="placeOrder()">체험 결제</button><p class="modal-note">체험 주문만 저장됩니다. 실제 결제와 재고 변경은 없습니다.</p>'
$html=$html.Replace($oldSummary,$newSummary)
$html=$html.Replace('</form></div></div>' + "`n" + '<div class="modal-backdrop" id="checkoutModal">', '</form><section class="order-history-section"><h3>내 주문 내역</h3><div id="orderHistory"><p class="empty">로그인 후 주문 내역을 볼 수 있어요.</p></div></section></div></div>' + "`n" + '<div class="modal-backdrop" id="checkoutModal">')
$completeModal=@'
<div class="modal-backdrop" id="orderCompleteModal"><div class="modal order-complete"><button class="close" onclick="closeModal('orderCompleteModal')">×</button><div class="complete-mark">✓</div><h2>주문이 저장됐어요</h2><p class="sub">체험 주문이며 실제 결제는 진행되지 않았습니다.</p><div class="complete-row"><span>주문 번호</span><strong id="completedOrderId">-</strong></div><div class="complete-row"><span>주문 합계</span><strong id="completedOrderTotal">0원</strong></div><p id="completedPoints" class="complete-points">적립 예정 0P</p><button class="primary full" onclick="closeModal('orderCompleteModal');openMyPage()">마이페이지에서 주문 보기</button></div></div>
'@
$html=$html.Replace('<div class="cart-drawer" id="cartDrawer">',$completeModal+"`n"+'<div class="cart-drawer" id="cartDrawer">')
$html=$html.Replace('</style></head>',' .order-history-section{margin-top:24px;border-top:1px solid var(--line);padding-top:18px}.order-history-section h3{font-size:15px;margin:0 0 12px}.order-card{border:1px solid var(--line);border-radius:9px;padding:14px;margin:10px 0}.order-heading,.order-total{display:flex;justify-content:space-between;gap:12px;align-items:center}.order-heading strong{font-size:11px}.order-heading span,.order-total span{font-size:10px;color:var(--muted)}.order-total{margin-top:9px}.order-total b{font-size:13px}.order-card ul{border-top:1px solid var(--line);padding:10px 0 0 18px;margin:10px 0 0;font-size:11px;line-height:1.8}.order-card li span{color:var(--muted)}.order-complete{text-align:center}.complete-mark{width:44px;height:44px;display:grid;place-items:center;background:#111;color:white;border-radius:50%;margin:0 auto 14px;font-size:22px}.complete-row{display:flex;justify-content:space-between;padding:12px 0;border-bottom:1px solid var(--line);font-size:12px}.complete-points{font-size:11px;color:var(--muted);margin:15px 0} .sold-out{color:#555!important}</style></head>')
Set-Content -Path $htmlPath -Value $html -Encoding UTF8
Copy-Item -Path $jsPath -Destination (Join-Path $root 'outputs\script.js') -Force
Copy-Item -Path $htmlPath -Destination (Join-Path $root 'outputs\index.html') -Force
