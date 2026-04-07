const express = require('express');
const mongoose = require('mongoose');
const cors = require('cors');
const dotenv = require('dotenv');
dotenv.config();

const app = express();
const PORT = process.env.PORT || 5000;

const allowedOrigins = [
  process.env.FRONTEND_URL || 'http://localhost:5173',
  'http://localhost:5173','http://localhost:3000','http://localhost:4173',
];
app.use(cors({
  origin: (origin, cb) => cb(null, true),
  credentials: true,
  methods: ['GET','POST','PUT','DELETE','OPTIONS'],
  allowedHeaders: ['Content-Type','Authorization'],
}));
app.use(express.json({ limit: '50mb' }));
app.use(express.urlencoded({ limit: '50mb', extended: true }));

mongoose.connect(process.env.MONGO_URI)
  .then(async () => {
    console.log('✅ MongoDB Connected');
    const User = require('./models/user');
    const exists = await User.findOne({ role: 'super_admin' });
    if (!exists) {
      await User.create({ name:'Super Admin', email:'super_admin@lms.com', password:'ADMIN123', role:'super_admin' });
      console.log('✅ Super admin created: super_admin@lms.com / ADMIN123');
    }
    require('./utils/deadlineScheduler');
  })
  .catch(err => { console.error('❌ MongoDB error:', err.message); process.exit(1); });

app.use('/api/auth', require('./routes/auth'));
app.use('/api/dashboard', require('./routes/dashboard'));
app.use('/api/courses', require('./routes/course'));
app.use('/api/users', require('./routes/users'));
app.use('/api/certificates', require('./routes/certificates'));
app.use('/api/learning-policies', require('./routes/learningPolicies'));
app.use('/api/site-settings', require('./routes/siteSettings'));
app.use('/api/analytics', require('./routes/analytics'));
app.use('/api/profile', require('./routes/profile'));
app.use('/api/notifications', require('./routes/notifications'));
app.use('/api/articles', require('./routes/articles'));
app.use('/api/backup', require('./routes/backup'));

app.get('/', (req, res) => res.json({ message: 'LMS API ✅', version: '1.0.0' }));
app.get('/api/health', (req, res) => res.json({ status:'ok', db: mongoose.connection.readyState===1?'connected':'disconnected', uptime: process.uptime() }));
app.use((req, res) => res.status(404).json({ success:false, message:`Route ${req.method} ${req.path} not found` }));
app.use((err, req, res, next) => { console.error('❌', err.message); res.status(500).json({ success:false, message:'Internal server error' }); });

app.listen(PORT, () => console.log(`🚀 Server → http://localhost:${PORT}`));
