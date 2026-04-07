import { createContext, useContext, useState, useEffect } from 'react';
import { apiFetch } from '../utils/api';
const AuthContext = createContext();
export const useAuth = () => useContext(AuthContext);
export const AuthProvider = ({ children }) => {
  const [user, setUser] = useState(null);
  const [loading, setLoading] = useState(true);
  useEffect(() => {
    const check = async () => {
      const token = localStorage.getItem('token');
      if (token) {
        try { const r=await apiFetch('/auth/me'); if(r.success) setUser(r.data); else localStorage.removeItem('token'); }
        catch { localStorage.removeItem('token'); }
      }
      setLoading(false);
    };
    check();
  }, []);
  const login = async (email, password) => {
    const r = await apiFetch('/auth/login', { method:'POST', body:{ email, password } });
    if (r.success) { localStorage.setItem('token', r.token); setUser(r.user); return r.user; }
  };
  const register = async (name, email, password) => {
    const r = await apiFetch('/auth/register', { method:'POST', body:{ name, email, password } });
    if (r.success) { localStorage.setItem('token', r.token); setUser(r.user); return r.user; }
  };
  const logout = () => { localStorage.removeItem('token'); setUser(null); };
  return <AuthContext.Provider value={{ user, loading, login, register, logout }}>{!loading && children}</AuthContext.Provider>;
};
