const http = require('node:http');
const httpProxy = require('http-proxy');

const upstream = process.env.SUPABASE_URL;
const publishableKey = process.env.SUPABASE_PUBLISHABLE_KEY;
const serviceRoleKey = process.env.SUPABASE_SERVICE_ROLE_KEY;
const adminUsername = String(process.env.ADMIN_USERNAME || '').trim().toLowerCase();
const adminPassword = String(process.env.ADMIN_PASSWORD || '');
if (!upstream || !/^https:\/\//i.test(upstream)) throw new Error('SUPABASE_URL must be an HTTPS URL');

const proxy = httpProxy.createProxyServer({ target: upstream, changeOrigin: true, secure: true, ws: true, xfwd: true });
proxy.on('error', (err, req, res) => {
  console.error('Upstream proxy error:', err.message);
  if (res && !res.headersSent) { res.writeHead(502, {'content-type':'application/json'}); res.end(JSON.stringify({error:'Upstream service temporarily unavailable'})); }
  else if (res && typeof res.destroy === 'function') res.destroy();
});

async function ensurePlatformAdmin() {
  if (!adminUsername || !adminPassword) {
    console.warn('ADMIN_USERNAME or ADMIN_PASSWORD is missing; initial admin bootstrap skipped.');
    return;
  }
  if (!publishableKey || !serviceRoleKey) throw new Error('Supabase admin keys are missing');
  if (!/^[a-z0-9][a-z0-9._-]{2,31}$/.test(adminUsername)) throw new Error('ADMIN_USERNAME must be 3-32 lowercase letters, numbers, dot, underscore or hyphen');
  if (adminPassword.length < 12) throw new Error('ADMIN_PASSWORD must be at least 12 characters');

  const email = adminUsername + '@users.track.invalid';
  const headers = {apikey:serviceRoleKey, authorization:'Bearer '+serviceRoleKey, 'content-type':'application/json'};
  let response = await fetch(upstream + '/auth/v1/admin/users', {
    method:'POST', headers,
    body:JSON.stringify({email, password:adminPassword, email_confirm:true, user_metadata:{username:adminUsername, full_name:adminUsername, track_role:'platform_admin'}})
  });
  let user;
  if (response.ok) {
    user = await response.json();
    user = user.user || user;
  } else {
    const failure = await response.json();
    if (response.status !== 422 && response.status !== 409) {
      throw new Error('Could not create initial admin: ' + (failure.msg || failure.message || failure.error_description || response.status));
    }
    const listResponse = await fetch(upstream + '/auth/v1/admin/users?page=1&per_page=1000', {headers});
    if (!listResponse.ok) throw new Error('Could not find the existing initial admin');
    const listed = await listResponse.json();
    const users = listed.users || listed;
    user = Array.isArray(users) ? users.find(x => String(x.email || '').toLowerCase() === email) : null;
    if (!user) throw new Error('The configured ADMIN_USERNAME is already in use by another account');
    const updateResponse = await fetch(upstream + '/auth/v1/admin/users/' + user.id, {
      method:'PUT', headers,
      body:JSON.stringify({password:adminPassword, email_confirm:true, user_metadata:{...(user.user_metadata || {}), username:adminUsername, full_name:adminUsername, track_role:'platform_admin'}})
    });
    if (!updateResponse.ok) throw new Error('Could not update the configured initial admin password');
    const updated = await updateResponse.json();
    user = updated.user || updated;
  }

  if (!user || !user.id) throw new Error('Supabase did not return the initial admin user ID');
  const grantResponse = await fetch(upstream + '/rest/v1/rpc/bootstrap_track_admin', {
    method:'POST', headers, body:JSON.stringify({p_user_id:user.id})
  });
  if (!grantResponse.ok) throw new Error('Could not grant TRACK platform administrator role: ' + await grantResponse.text());
  console.log('TRACK initial platform administrator is ready:', adminUsername);
}

function send(res, status, data) {
  res.writeHead(status, {'content-type':'application/json; charset=utf-8','cache-control':'no-store'});
  res.end(JSON.stringify(data));
}
async function readJson(req) {
  let body=''; for await (const chunk of req) { body += chunk; if (body.length > 16000) throw new Error('Request too large'); }
  return JSON.parse(body || '{}');
}
async function createManagedUser(req, res) {
  if (!publishableKey || !serviceRoleKey) return send(res, 503, {error:'Server auth keys are not configured'});
  const token = (req.headers.authorization || '').replace(/^Bearer\s+/i, '');
  if (!token) return send(res, 401, {error:'Authentication required'});
  const userResponse = await fetch(upstream + '/auth/v1/user', {headers:{apikey:publishableKey, authorization:'Bearer '+token}});
  if (!userResponse.ok) return send(res, 401, {error:'Invalid or expired session'});
  const caller = await userResponse.json();

  const adminResponse = await fetch(upstream + '/rest/v1/rpc/is_track_platform_admin', {
    method:'POST', headers:{apikey:publishableKey, authorization:'Bearer '+token, 'content-type':'application/json'}, body:'{}'
  });
  if (!adminResponse.ok || await adminResponse.json() !== true) return send(res, 403, {error:'Only TRACK platform administrators can create accounts'});

  let input;
  try { input = await readJson(req); } catch (_) { return send(res, 400, {error:'Invalid request body'}); }
  const username = String(input.username || '').trim().toLowerCase();
  const password = String(input.password || '');
  const role = String(input.role || '');
  const companyId = String(input.company_id || '');
  if (!/^[a-z0-9][a-z0-9._-]{2,31}$/.test(username)) return send(res, 400, {error:'Username must be 3-32 characters: letters, numbers, dot, underscore or hyphen'});
  if (password.length < 10) return send(res, 400, {error:'Password must be at least 10 characters'});
  if (!['courier','dispatcher'].includes(role)) return send(res, 400, {error:'Role must be courier or dispatcher'});
  if (!/^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(companyId)) return send(res, 400, {error:'Choose a valid company'});

  const companyCheck = await fetch(upstream + '/rest/v1/companies?id=eq.' + encodeURIComponent(companyId) + '&is_active=eq.true&select=id', {
    headers:{apikey:serviceRoleKey, authorization:'Bearer '+serviceRoleKey}
  });
  if (!companyCheck.ok) return send(res, 502, {error:'Could not verify the selected company'});
  const activeCompanies = await companyCheck.json();
  if (!Array.isArray(activeCompanies) || activeCompanies.length !== 1) return send(res, 400, {error:'The selected company is not active'});

  const email = username + '@users.track.invalid';
  const createResponse = await fetch(upstream + '/auth/v1/admin/users', {
    method:'POST',
    headers:{apikey:serviceRoleKey, authorization:'Bearer '+serviceRoleKey, 'content-type':'application/json'},
    body:JSON.stringify({email, password, email_confirm:true, user_metadata:{username, full_name:username}})
  });
  const created = await createResponse.json();
  if (!createResponse.ok) return send(res, createResponse.status, {error:created.msg || created.message || created.error_description || 'Could not create user'});
  const userId = created.id || created.user?.id;
  if (!userId) return send(res, 502, {error:'Auth created a user but returned no user ID'});

  const membershipResponse = await fetch(upstream + '/rest/v1/company_members', {
    method:'POST',
    headers:{apikey:serviceRoleKey, authorization:'Bearer '+serviceRoleKey, 'content-type':'application/json', Prefer:'return=minimal'},
    body:JSON.stringify({company_id:companyId,user_id:userId,role,is_active:true})
  });
  if (!membershipResponse.ok) {
    await fetch(upstream + '/auth/v1/admin/users/' + userId, {method:'DELETE',headers:{apikey:serviceRoleKey,authorization:'Bearer '+serviceRoleKey}});
    const err = await membershipResponse.text();
    console.error('Membership insert failed; rolled back user:', err);
    return send(res, 400, {error:'Account could not be assigned to the selected company'});
  }
  console.log('Managed account created by platform admin:', caller.id, 'role:', role);
  return send(res, 201, {ok:true, username, role, user_id:userId});
}

const server = http.createServer(async (req, res) => {
  if (req.url === '/health' || req.url === '/healthz') return send(res, 200, {status:'ok',service:'TRACK HTTPS gateway'});
  if (req.method === 'POST' && req.url === '/admin/users') {
    try { return await createManagedUser(req,res); }
    catch (err) { console.error('Admin user creation error:',err.message); return send(res,500,{error:'Unexpected server error'}); }
  }
  proxy.web(req,res);
});
server.on('upgrade',(req,socket,head)=>proxy.ws(req,socket,head));
ensurePlatformAdmin().catch(err => console.error('TRACK admin bootstrap failed:', err.message)).finally(() => {
  server.listen(Number(process.env.PORT || 3000),'0.0.0.0',()=>console.log('TRACK HTTPS gateway listening'));
});
