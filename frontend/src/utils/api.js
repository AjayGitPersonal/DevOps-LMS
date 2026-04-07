const PRODUCTION_API_URL = 'https://learning-management-system-team-48.up.railway.app/api';
function getApiUrl() {
  if (import.meta.env.DEV) return 'http://localhost:5000/api';
  if (import.meta.env.VITE_API_URL) return import.meta.env.VITE_API_URL;
  if (window.location.port==='3000'||window.location.port==='') return '/api';
  return PRODUCTION_API_URL;
}
export const API_URL = getApiUrl();
export async function apiFetch(endpoint, options={}) {
  const token=localStorage.getItem('token');
  const headers={'Content-Type':'application/json',...options.headers};
  if (token) headers['Authorization']=`Bearer ${token}`;
  const config={method:options.method||'GET',headers};
  if (options.body) config.body=typeof options.body==='object'?JSON.stringify(options.body):options.body;
  try {
    const res=await fetch(`${API_URL}${endpoint}`,config);
    const ct=res.headers.get('content-type');
    if (!ct||!ct.includes('application/json')) { if(!res.ok) throw new Error(`HTTP ${res.status}: ${res.statusText}`); return {success:true}; }
    const data=await res.json();
    if (!res.ok) { if(res.status===401){ localStorage.removeItem('token'); if(window.location.pathname!=='/login') window.location.href='/login'; } throw new Error(data.message||`HTTP ${res.status}`); }
    return data;
  } catch(e){ if(e.name==='TypeError'&&e.message.includes('fetch')) throw new Error('Cannot connect to server. Check your connection.'); throw e; }
}
