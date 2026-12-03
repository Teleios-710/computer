(() => {
  const gate = document.getElementById('adminGate');
  const app = document.getElementById('adminApp');
  const notice = document.getElementById('adminNotice');
  const grades = ['WELCOME', 'SILVER', 'GOLD', 'VIP'];
  const roles = ['member', 'admin'];
  const orderStatuses = ['결제완료', '배송중', '배송완료', '취소'];
  let members = [];
  let orders = [];

  const escapeHtml = value => String(value ?? '').replace(/[&<>"']/g, char => ({
    '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;'
  })[char]);
  const won = value => `${new Intl.NumberFormat('ko-KR').format(Number(value) || 0)}원`;
  const dateText = value => value ? new Intl.DateTimeFormat('ko-KR', { dateStyle: 'medium', timeStyle: 'short' }).format(new Date(value)) : '—';

  function showNotice(message, type = 'success') {
    notice.textContent = message;
    notice.className = `notice visible ${type}`;
    window.scrollTo({ top: 0, behavior: 'smooth' });
  }

  function redirectToShop() {
    window.location.replace('./index.html');
  }

  async function verifyAdmin() {
    const { data: sessionData, error: sessionError } = await db.auth.getSession();
    if (sessionError || !sessionData.session?.user) {
      redirectToShop();
      return false;
    }

    const { data: profile, error: profileError } = await db
      .from('shop_profiles')
      .select('role')
      .eq('id', sessionData.session.user.id)
      .maybeSingle();

    if (profileError || profile?.role !== 'admin') {
      redirectToShop();
      return false;
    }

    gate.hidden = true;
    app.hidden = false;
    return true;
  }

  function renderMembers() {
    const query = document.getElementById('memberSearch').value.trim().toLocaleLowerCase('ko-KR');
    const grade = document.getElementById('gradeFilter').value;
    const filtered = members.filter(member =>
      String(member.name ?? '').toLocaleLowerCase('ko-KR').includes(query) && (!grade || member.grade === grade)
    );
    const tbody = document.getElementById('memberRows');
    if (!filtered.length) {
      tbody.innerHTML = '<tr><td colspan="8" class="empty">조건에 맞는 회원이 없습니다.</td></tr>';
      return;
    }

    tbody.innerHTML = filtered.map(member => `<tr data-member-id="${escapeHtml(member.id)}">
      <td class="name-cell">${escapeHtml(member.name || '—')}</td>
      <td class="email-cell">${escapeHtml(member.email)}</td>
      <td>${escapeHtml(member.phone || '—')}</td>
      <td><select class="cell-control grade-control" aria-label="등급">${grades.map(value => `<option value="${value}" ${member.grade === value ? 'selected' : ''}>${value}</option>`).join('')}</select></td>
      <td><input class="cell-control points-input" type="number" min="0" step="1" value="${Math.max(0, Number(member.points) || 0)}" aria-label="포인트"></td>
      <td><select class="cell-control role-control" aria-label="역할">${roles.map(value => `<option value="${value}" ${member.role === value ? 'selected' : ''}>${value}</option>`).join('')}</select></td>
      <td class="date-cell">${escapeHtml(dateText(member.created_at))}</td>
      <td><button class="save-button member-save" type="button">저장</button></td>
    </tr>`).join('');

    tbody.querySelectorAll('.member-save').forEach(button => button.addEventListener('click', saveMember));
  }

  async function loadMembers() {
    const { data, error } = await db.from('shop_profiles')
      .select('id,email,name,phone,grade,points,role,created_at')
      .order('created_at', { ascending: false });
    if (error) {
      document.getElementById('memberRows').innerHTML = `<tr><td colspan="8" class="empty">회원 목록을 불러오지 못했습니다: ${escapeHtml(error.message)}</td></tr>`;
      throw error;
    }
    members = data || [];
    document.getElementById('memberCount').textContent = new Intl.NumberFormat('ko-KR').format(members.length);
    renderMembers();
  }

  async function saveMember(event) {
    const button = event.currentTarget;
    const row = button.closest('tr');
    const userId = row.dataset.memberId;
    const grade = row.querySelector('.grade-control').value;
    const rawPoints = row.querySelector('.points-input').value.trim();
    const role = row.querySelector('.role-control').value;
    const points = Number(rawPoints);
    if (!/^\d+$/.test(rawPoints) || !Number.isSafeInteger(points) || points < 0) {
      showNotice('포인트는 0 이상의 정수로 입력해 주세요.', 'error');
      return;
    }
    if (!grades.includes(grade) || !roles.includes(role)) {
      showNotice('등급 또는 역할을 목록에서 선택해 주세요.', 'error');
      return;
    }

    button.disabled = true;
    try {
      const { error } = await db.rpc('shop_admin_update_member', {
        p_user_id: userId,
        p_grade: grade,
        p_points: points,
        p_role: role
      });
      if (error) throw error;
      showNotice('회원 정보를 저장했습니다.');
      await loadMembers();
    } catch (error) {
      showNotice(`회원 정보 저장에 실패했습니다: ${error.message}`, 'error');
    } finally {
      button.disabled = false;
    }
  }

  function renderOrders() {
    const tbody = document.getElementById('orderRows');
    if (!orders.length) {
      tbody.innerHTML = '<tr><td colspan="6" class="empty">주문 내역이 없습니다.</td></tr>';
      return;
    }
    const memberById = new Map(members.map(member => [String(member.id), member]));
    tbody.innerHTML = orders.map(order => {
      const customer = memberById.get(String(order.user_id));
      const statusOptions = orderStatuses.map(value => `<option value="${value}" ${order.status === value ? 'selected' : ''}>${value}</option>`).join('');
      return `<tr data-order-id="${escapeHtml(order.id)}">
        <td>#${escapeHtml(order.id)}</td>
        <td>${escapeHtml(customer?.name || customer?.email || order.user_id || '—')}</td>
        <td class="date-cell">${escapeHtml(dateText(order.created_at))}</td>
        <td>${won(order.total)}</td>
        <td><select class="cell-control status-select" aria-label="주문 상태">${statusOptions}</select></td>
        <td><button class="status-save" type="button">저장</button></td>
      </tr>`;
    }).join('');
    tbody.querySelectorAll('.status-save').forEach(button => button.addEventListener('click', saveOrderStatus));
  }

  async function loadOrders() {
    const { data, error } = await db.from('shop_orders')
      .select('id,user_id,total,status,created_at')
      .order('created_at', { ascending: false });
    if (error) {
      document.getElementById('orderRows').innerHTML = `<tr><td colspan="6" class="empty">주문 목록을 불러오지 못했습니다: ${escapeHtml(error.message)}</td></tr>`;
      throw error;
    }
    orders = data || [];
    document.getElementById('orderCount').textContent = new Intl.NumberFormat('ko-KR').format(orders.length);
    document.getElementById('orderTotal').textContent = won(orders.reduce((sum, order) => sum + (Number(order.total) || 0), 0));
    renderOrders();
  }

  async function saveOrderStatus(event) {
    const button = event.currentTarget;
    const row = button.closest('tr');
    const orderId = row.dataset.orderId;
    const status = row.querySelector('.status-select').value;
    if (!orderStatuses.includes(status)) {
      showNotice('목록에서 주문 상태를 선택해 주세요.', 'error');
      return;
    }
    button.disabled = true;
    try {
      const { error } = await db.from('shop_orders').update({ status }).eq('id', orderId);
      if (error) throw error;
      showNotice('주문 상태를 저장했습니다.');
      await loadOrders();
    } catch (error) {
      showNotice(`주문 상태 저장에 실패했습니다: ${error.message}`, 'error');
    } finally {
      button.disabled = false;
    }
  }

  document.getElementById('memberSearch').addEventListener('input', renderMembers);
  document.getElementById('gradeFilter').addEventListener('change', renderMembers);

  verifyAdmin().then(async allowed => {
    if (!allowed) return;
    try {
      await loadMembers();
      await loadOrders();
    } catch (error) {
      showNotice(`관리자 데이터를 불러오지 못했습니다: ${error.message}`, 'error');
    }
  });
})();
