import { useState, useEffect } from 'react';
import { apiFetch } from '../utils/api';
export function useBranding() {
  const [settings, setSettings] = useState({ companyName:'LMS Platform', tagline:'Learn. Grow. Succeed.', primaryColor:'#5f82f3', secondaryColor:'#2a2580', logoUrl:'' });
  const [loading, setLoading] = useState(true);
  const fetch = async () => {
    try { const r=await apiFetch('/site-settings'); if(r.success&&r.data) setSettings(r.data); }
    catch(e){ console.error('Branding error:',e.message); }
    finally { setLoading(false); }
  };
  useEffect(() => { fetch(); }, []);
  return { settings, loading, refetch: fetch };
}
export default useBranding;
