#!/usr/bin/env bash
# =============================================================================
# LMS Fix Script - Run this INSIDE your cloned repo root
# Usage: chmod +x apply-fixes.sh && ./apply-fixes.sh
# =============================================================================
set -e
GREEN='\033[0;32m'; YELLOW='\033[1;33m'; BLUE='\033[0;34m'; NC='\033[0m'
echo -e "${BLUE}========================================${NC}"
echo -e "${BLUE}  LMS Auto-Fix Script                  ${NC}"
echo -e "${BLUE}========================================${NC}"

# ── Create directories ────────────────────────────────────────────────────────
mkdir -p backend/{middleware,models,routes,utils}
mkdir -p frontend/src/{components/{layout,dashboard,courses,users,ui,common,icons},context,hooks,pages/{auth,courses,dashboard,users,settings,reports,certificates,inbox,analytics,knowledge,students},utils}
echo -e "${GREEN}✅ Directories ready${NC}"

# =============================================================================
# BACKEND FILES
# =============================================================================

# ── backend/.env ─────────────────────────────────────────────────────────────
cat > backend/.env << 'ENVEOF'
MONGO_URI=mongodb://localhost:27017/lms
PORT=5000
JWT_SECRET=lms_super_secret_jwt_key_2024_change_in_production_abc123xyz789
GMAIL_USER=your_gmail@gmail.com
GMAIL_APP_PASSWORD=your_16_char_app_password
FRONTEND_URL=http://localhost:5173
ENVEOF
echo -e "${GREEN}✅ backend/.env${NC}"

# ── backend/package.json ──────────────────────────────────────────────────────
cat > backend/package.json << 'EOF'
{
  "name": "backend",
  "version": "1.0.0",
  "main": "server.js",
  "scripts": {
    "start": "node server.js",
    "dev": "nodemon server.js",
    "test": "nodemon server.js"
  },
  "dependencies": {
    "bcryptjs": "^3.0.3",
    "cors": "^2.8.6",
    "dotenv": "^17.2.3",
    "express": "^5.2.1",
    "jsonwebtoken": "^9.0.3",
    "mongoose": "^9.1.5",
    "node-cron": "^4.2.1",
    "nodemailer": "^7.0.12",
    "nodemon": "^3.1.11"
  }
}
EOF
echo -e "${GREEN}✅ backend/package.json${NC}"

# ── backend/server.js ─────────────────────────────────────────────────────────
cat > backend/server.js << 'EOF'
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
EOF
echo -e "${GREEN}✅ backend/server.js${NC}"

# ── backend/.dockerignore ─────────────────────────────────────────────────────
cat > backend/.dockerignore << 'EOF'
node_modules
.env
.git
*.md
backups/
npm-debug.log*
EOF

# ── backend/Dockerfile ────────────────────────────────────────────────────────
cat > backend/Dockerfile << 'EOF'
FROM node:20.18-alpine
WORKDIR /app
COPY package*.json ./
RUN npm install --omit=dev
COPY . .
EXPOSE 5000
HEALTHCHECK --interval=30s --timeout=10s --start-period=40s --retries=3 \
  CMD wget -qO- http://localhost:5000/api/health || exit 1
CMD ["node", "server.js"]
EOF
echo -e "${GREEN}✅ backend/Dockerfile${NC}"

# ── backend/middleware/auth.js ────────────────────────────────────────────────
cat > backend/middleware/auth.js << 'EOF'
const jwt = require('jsonwebtoken');
const User = require('../models/user');

exports.protect = async (req, res, next) => {
  let token;
  if (req.headers.authorization && req.headers.authorization.startsWith('Bearer'))
    token = req.headers.authorization.split(' ')[1];
  if (!token) return res.status(401).json({ success:false, message:'Not authorized' });
  try {
    const decoded = jwt.verify(token, process.env.JWT_SECRET);
    const user = await User.findById(decoded.id);
    if (!user) return res.status(401).json({ success:false, message:'User not found' });
    if (!user.isActive) return res.status(403).json({ success:false, message:'Account deactivated', accountDeactivated:true });
    req.user = user; next();
  } catch (err) { return res.status(401).json({ success:false, message:'Not authorized' }); }
};

exports.authorize = (...roles) => (req, res, next) => {
  if (!req.user) return res.status(401).json({ success:false, message:'Not authenticated' });
  if (!roles.includes(req.user.role))
    return res.status(403).json({ success:false, message:`Role '${req.user.role}' not authorized` });
  next();
};
EOF
echo -e "${GREEN}✅ backend/middleware/auth.js${NC}"

# ── backend/models/user.js ────────────────────────────────────────────────────
cat > backend/models/user.js << 'EOF'
const mongoose = require('mongoose');
const bcrypt = require('bcryptjs');
const jwt = require('jsonwebtoken');
const crypto = require('crypto');

const UserSchema = new mongoose.Schema({
  name:{ type:String, required:true },
  email:{ type:String, required:true, unique:true, match:[/^\w+([\.-]?\w+)*@\w+([\.-]?\w+)*(\.\w{2,3})+$/,'Invalid email'] },
  password:{ type:String, required:true, minlength:6, select:false },
  role:{ type:String, enum:['super_admin','admin','trainer','learner'], default:'learner' },
  organizationId:{ type:mongoose.Schema.Types.ObjectId, ref:'Organization' },
  isActive:{ type:Boolean, default:true },
  profilePhoto:{ type:String, default:null },
  emailAlertsEnabled:{ type:Boolean, default:true },
  createdByAdmin:{ type:mongoose.Schema.Types.ObjectId, ref:'User', default:null },
  savedArticles:[{ type:mongoose.Schema.Types.ObjectId, ref:'Article' }],
  resetPasswordToken:String,
  resetPasswordExpire:Date,
  createdAt:{ type:Date, default:Date.now }
});

UserSchema.pre('save', async function() {
  if (!this.isModified('password')) return;
  const salt = await bcrypt.genSalt(10);
  this.password = await bcrypt.hash(this.password, salt);
});
UserSchema.methods.getSignedJwtToken = function() {
  return jwt.sign({ id:this._id, role:this.role }, process.env.JWT_SECRET, { expiresIn:'30d' });
};
UserSchema.methods.matchPassword = async function(entered) { return await bcrypt.compare(entered, this.password); };
UserSchema.methods.generatePasswordResetToken = function() {
  const token = crypto.randomBytes(20).toString('hex');
  this.resetPasswordToken = crypto.createHash('sha256').update(token).digest('hex');
  this.resetPasswordExpire = Date.now() + 10*60*1000;
  return token;
};
module.exports = mongoose.model('User', UserSchema);
EOF
echo -e "${GREEN}✅ backend/models/user.js${NC}"

# ── backend/models/course.js ──────────────────────────────────────────────────
cat > backend/models/course.js << 'EOF'
const mongoose = require('mongoose');
const QuestionSchema = new mongoose.Schema({ question:{type:String,required:true}, type:{type:String,enum:['mcq','true_false'],default:'mcq'}, options:[String], correctAnswer:{type:Number,default:0}, points:{type:Number,default:1} });
const LessonSchema = new mongoose.Schema({ title:{type:String,default:'Untitled Lesson'}, type:{type:String,enum:['video','document','link','text','quiz','assessment'],default:'text'}, content:String, questions:[QuestionSchema], duration:{type:Number,default:0}, passingPercentage:{type:Number,default:70,min:0,max:100}, maxAttempts:{type:Number,default:0}, timeLimit:{type:Number,default:0}, order:{type:Number,default:0} });
const ModuleSchema = new mongoose.Schema({ title:{type:String,default:'Untitled Module'}, description:String, lessons:[LessonSchema], order:{type:Number,default:0} });
const AppealSchema = new mongoose.Schema({ status:{type:String,enum:['none','pending','approved','rejected','resolved'],default:'none'}, reason:String, date:Date, reviewedBy:{type:mongoose.Schema.Types.ObjectId,ref:'User'}, reviewedAt:Date, comment:String });
const EnrollmentSchema = new mongoose.Schema({
  userId:{type:mongoose.Schema.Types.ObjectId,ref:'User',required:true},
  enrolledAt:{type:Date,default:Date.now}, progress:{type:Number,default:0,min:0,max:100},
  completedLessons:[{type:String}], completed:{type:Boolean,default:false}, completedAt:Date,
  certificateIssued:{type:Boolean,default:false}, deadline:{type:Date,default:null},
  isMandatory:{type:Boolean,default:false}, remindersSent:[{type:String,enum:['3day','1day']}],
  enrolledBy:{type:mongoose.Schema.Types.ObjectId,ref:'User',default:null},
  quizResults:[{ lessonId:String, attempts:[{score:Number,totalPoints:Number,percentage:Number,passed:Boolean,date:{type:Date,default:Date.now}}], bestScore:{type:Number,default:0}, isPassed:{type:Boolean,default:false}, appeal:AppealSchema }],
  assessmentResults:[{ lessonId:String, submissionFile:String, submissionDate:{type:Date,default:Date.now}, score:Number, isPassed:{type:Boolean,default:false}, feedback:String, status:{type:String,enum:['submitted','graded','failed','passed','approved_for_resubmission'],default:'submitted'}, appeal:AppealSchema }]
});
const CourseSchema = new mongoose.Schema({
  title:{type:String,required:true,trim:true,maxlength:100}, description:{type:String,required:true,maxlength:2000},
  thumbnail:{type:String,default:null}, category:{type:String,default:'General'}, tags:[String],
  difficulty:{type:String,enum:['beginner','intermediate','advanced'],default:'beginner'}, duration:{type:Number,default:0},
  modules:[ModuleSchema], enrollments:[EnrollmentSchema], status:{type:String,enum:['draft','published','archived'],default:'draft'},
  createdBy:{type:mongoose.Schema.Types.ObjectId,ref:'User',required:true}, organizationId:{type:mongoose.Schema.Types.ObjectId,ref:'Organization'},
  passingScore:{type:Number,default:70,min:0,max:100}, certificateEnabled:{type:Boolean,default:true},
  recommendedArticles:[{type:mongoose.Schema.Types.ObjectId,ref:'Article'}], createdAt:{type:Date,default:Date.now}, updatedAt:{type:Date,default:Date.now}
});
CourseSchema.pre('save', function(){ this.updatedAt=Date.now(); });
CourseSchema.methods.getEnrollment = function(userId){ return this.enrollments.find(e=>e.userId.toString()===userId.toString()); };
CourseSchema.virtual('totalLessons').get(function(){ let c=0; this.modules.forEach(m=>c+=m.lessons.length); return c; });
CourseSchema.virtual('enrolledCount').get(function(){ return this.enrollments.length; });
module.exports = mongoose.model('Course', CourseSchema);
EOF
echo -e "${GREEN}✅ backend/models/course.js${NC}"

# ── backend/models/notification.js ───────────────────────────────────────────
cat > backend/models/notification.js << 'EOF'
const mongoose = require('mongoose');
const NotificationSchema = new mongoose.Schema({
  recipient:{type:mongoose.Schema.Types.ObjectId,ref:'User',required:true},
  type:{type:String,enum:['enrollment','deadline','appeal_update','grading','submission','general'],default:'general'},
  title:{type:String,required:true}, message:{type:String,required:true},
  link:{type:String,default:null}, read:{type:Boolean,default:false},
  emailSent:{type:Boolean,default:false}, createdAt:{type:Date,default:Date.now}
});
NotificationSchema.index({ recipient:1, read:1, createdAt:-1 });
module.exports = mongoose.model('Notification', NotificationSchema);
EOF

# ── backend/models/article.js ─────────────────────────────────────────────────
cat > backend/models/article.js << 'EOF'
const mongoose = require('mongoose');
const ArticleSchema = new mongoose.Schema({
  title:{type:String,required:true,trim:true,maxlength:200},
  content:{type:String,required:true}, category:{type:String,default:'General'},
  tags:[{type:String}], author:{type:mongoose.Schema.Types.ObjectId,ref:'User',required:true},
  status:{type:String,enum:['draft','published'],default:'draft'},
  createdAt:{type:Date,default:Date.now}, updatedAt:{type:Date,default:Date.now}
});
ArticleSchema.pre('save', function(){ this.updatedAt=Date.now(); });
module.exports = mongoose.model('Article', ArticleSchema);
EOF

# ── backend/models/certificate.js ────────────────────────────────────────────
cat > backend/models/certificate.js << 'EOF'
const mongoose = require('mongoose');
const CertificateSchema = new mongoose.Schema({
  certificateId:{type:String,required:true,unique:true},
  user:{type:mongoose.Schema.Types.ObjectId,ref:'User',required:true},
  course:{type:mongoose.Schema.Types.ObjectId,ref:'Course',required:true},
  issueDate:{type:Date,default:Date.now}, grade:{type:Number}
});
module.exports = mongoose.model('Certificate', CertificateSchema);
EOF

# ── backend/models/learningPolicy.js ─────────────────────────────────────────
cat > backend/models/learningPolicy.js << 'EOF'
const mongoose = require('mongoose');
const LearningPolicySchema = new mongoose.Schema({
  name:{type:String,required:true,unique:true}, description:{type:String,required:true},
  value:{type:String,required:true}, type:{type:String,enum:['number','boolean'],required:true},
  enabled:{type:Boolean,default:true}, updatedBy:{type:mongoose.Schema.Types.ObjectId,ref:'User'},
  updatedAt:{type:Date,default:Date.now}
});
LearningPolicySchema.pre('save', function(){ this.updatedAt=Date.now(); });
module.exports = mongoose.model('LearningPolicy', LearningPolicySchema);
EOF

# ── backend/models/siteSettings.js ───────────────────────────────────────────
cat > backend/models/siteSettings.js << 'EOF'
const mongoose = require('mongoose');
const SiteSettingsSchema = new mongoose.Schema({
  companyName:{type:String,default:'LMS Platform'}, tagline:{type:String,default:'Learn. Grow. Succeed.'},
  primaryColor:{type:String,default:'#5f82f3'}, secondaryColor:{type:String,default:'#2a2580'},
  logoUrl:{type:String,default:''}, updatedBy:{type:mongoose.Schema.Types.ObjectId,ref:'User'},
  updatedAt:{type:Date,default:Date.now}
});
SiteSettingsSchema.statics.getSettings = async function(){ let s=await this.findOne(); if(!s) s=await this.create({}); return s; };
SiteSettingsSchema.pre('save', function(){ this.updatedAt=Date.now(); });
module.exports = mongoose.model('SiteSettings', SiteSettingsSchema);
EOF
echo -e "${GREEN}✅ All backend models${NC}"

# ── backend/utils/emailService.js ────────────────────────────────────────────
cat > backend/utils/emailService.js << 'EOF'
const nodemailer = require('nodemailer');
const createTransporter = () => {
  if (!process.env.GMAIL_USER || !process.env.GMAIL_APP_PASSWORD) return null;
  return nodemailer.createTransport({ service:'gmail', auth:{ user:process.env.GMAIL_USER, pass:process.env.GMAIL_APP_PASSWORD } });
};
const sendEmail = async (options) => {
  try {
    const t = createTransporter();
    if (!t) { console.log('📧 Email not configured'); return false; }
    await t.sendMail({ from:`"LMS Platform" <${process.env.GMAIL_USER}>`, to:options.to, subject:options.subject, text:options.text, html:options.html||options.text });
    return true;
  } catch(e){ console.error('📧 Email error:',e.message); return false; }
};
const sendNotificationEmail = async (user, type, data) => {
  if (!user.emailAlertsEnabled) return false;
  let subject='', text='';
  switch(type){
    case 'enrollment': subject=`Enrolled in: ${data.courseName}`; text=`Hello ${user.name},\n\nYou have been enrolled in "${data.courseName}".${data.deadline?'\nDeadline: '+new Date(data.deadline).toLocaleDateString():''}${data.isMandatory?'\nThis is mandatory.':''}\n\nStart learning!`; break;
    case 'deadline': subject=`Deadline Reminder: ${data.courseName}`; text=`Hello ${user.name},\n\n"${data.courseName}" is due on ${new Date(data.deadline).toLocaleDateString()}.`; break;
    case 'appeal_update': subject=`Appeal ${data.status}: ${data.courseName}`; text=`Hello ${user.name},\n\nAppeal for "${data.lessonTitle}" in "${data.courseName}" has been ${data.status}.\n${data.comment?'Comment: '+data.comment:''}`; break;
    case 'grading': subject=`Assessment Graded: ${data.courseName}`; text=`Hello ${user.name},\n\n"${data.lessonTitle}" graded: ${data.score}% — ${data.passed?'Passed':'Failed'}.\n${data.feedback?'Feedback: '+data.feedback:''}`; break;
    default: subject=data.title||'LMS Notification'; text=data.message||'You have a new notification.';
  }
  return await sendEmail({ to:user.email, subject, text });
};
module.exports = { sendEmail, sendNotificationEmail };
EOF
echo -e "${GREEN}✅ backend/utils/emailService.js${NC}"

# ── backend/utils/deadlineScheduler.js ───────────────────────────────────────
cat > backend/utils/deadlineScheduler.js << 'EOF'
const cron = require('node-cron');
const Course = require('../models/course');
const { createNotification } = require('../routes/notifications');
const checkDeadlines = async () => {
  try {
    const now = new Date();
    const courses = await Course.find({ 'enrollments.deadline':{ $exists:true, $ne:null } });
    let sent = 0;
    for (const course of courses) {
      let mod = false;
      for (const e of course.enrollments) {
        if (!e.deadline || e.completed || e.progress>=100) continue;
        const days = Math.ceil((new Date(e.deadline)-now)/(1000*60*60*24));
        if (!e.remindersSent) e.remindersSent=[];
        let type = null;
        if (days<=3&&days>1&&!e.remindersSent.includes('3day')) type='3day';
        else if (days<=1&&days>=0&&!e.remindersSent.includes('1day')) type='1day';
        if (type) {
          const daysText=days<=1?'tomorrow':`in ${days} days`;
          await createNotification(e.userId,'deadline',`${type==='1day'?'URGENT: ':''}Course deadline ${daysText}`,`"${course.title}" is due ${daysText}.`,`/courses/${course._id}`,{ courseName:course.title, deadline:e.deadline });
          e.remindersSent.push(type); sent++; mod=true;
        }
      }
      if (mod) await course.save();
    }
    if (sent>0) console.log(`[Scheduler] ${sent} reminders sent`);
  } catch(e){ console.error('[Scheduler]',e.message); }
};
cron.schedule('0 * * * *', checkDeadlines);
setTimeout(checkDeadlines, 5000);
console.log('[Scheduler] ✅ Initialized');
module.exports = { checkDeadlines };
EOF
echo -e "${GREEN}✅ backend/utils/deadlineScheduler.js${NC}"

# ── backend/routes/auth.js ────────────────────────────────────────────────────
cat > backend/routes/auth.js << 'EOF'
const express = require('express');
const router = express.Router();
const User = require('../models/user');
const LearningPolicy = require('../models/learningPolicy');
const { protect } = require('../middleware/auth');
router.use('/', require('./passwordReset'));
const sendToken = (user,code,res) => {
  const token = user.getSignedJwtToken();
  res.status(code).json({ success:true, token, user:{ id:user._id, name:user.name, email:user.email, role:user.role } });
};
router.post('/register', async (req,res) => {
  try {
    const { name,email,password } = req.body;
    const pol = await LearningPolicy.findOne({ name:'User Registration Disabled' });
    if (pol&&pol.enabled&&pol.value==='true') return res.status(403).json({ success:false, message:'Registrations are disabled.', registrationDisabled:true });
    if (await User.findOne({email})) return res.status(400).json({ success:false, message:'User already exists' });
    const user = await User.create({ name,email,password,role:'learner' });
    sendToken(user,201,res);
  } catch(e){ res.status(400).json({ success:false, message:e.message }); }
});
router.post('/login', async (req,res) => {
  try {
    const { email,password } = req.body;
    if (!email||!password) return res.status(400).json({ success:false, message:'Provide email and password' });
    const user = await User.findOne({email}).select('+password');
    if (!user||!await user.matchPassword(password)) return res.status(401).json({ success:false, message:'Invalid credentials' });
    if (!user.isActive) return res.status(403).json({ success:false, message:'Account deactivated.', accountDeactivated:true });
    sendToken(user,200,res);
  } catch(e){ res.status(400).json({ success:false, message:e.message }); }
});
router.post('/create-user', protect, async (req,res) => {
  try {
    const { name,email,password,role } = req.body;
    const cr = req.user.role;
    if (cr==='super_admin'&&!['admin','trainer','learner'].includes(role)) return res.status(400).json({ success:false, message:'Invalid role' });
    if (cr==='admin'&&!['trainer','learner'].includes(role)) return res.status(403).json({ success:false, message:'Admins can only create trainers/learners' });
    if (!['super_admin','admin'].includes(cr)) return res.status(403).json({ success:false, message:'Not authorized' });
    if (await User.findOne({email})) return res.status(400).json({ success:false, message:'User already exists' });
    const user = await User.create({ name,email,password,role, organizationId:req.user.organizationId, createdByAdmin:req.user.id });
    res.status(201).json({ success:true, data:{ id:user._id,name:user.name,email:user.email,role:user.role } });
  } catch(e){ res.status(400).json({ success:false, message:e.message }); }
});
router.get('/me', protect, async (req,res) => {
  try { res.status(200).json({ success:true, data:await User.findById(req.user.id) }); }
  catch(e){ res.status(500).json({ success:false, message:'Server Error' }); }
});
module.exports = router;
EOF

# ── backend/routes/passwordReset.js ──────────────────────────────────────────
cat > backend/routes/passwordReset.js << 'EOF'
const express = require('express');
const router = express.Router();
const crypto = require('crypto');
const nodemailer = require('nodemailer');
const User = require('../models/user');
router.post('/forgot-password', async (req,res) => {
  try {
    const user = await User.findOne({ email:req.body.email });
    if (!user) return res.status(404).json({ success:false, message:'No user with that email' });
    const token = user.generatePasswordResetToken();
    await user.save({ validateBeforeSave:false });
    const url = `${process.env.FRONTEND_URL||'http://localhost:5173'}/reset-password/${token}`;
    console.log('Reset URL:', url);
    if (process.env.GMAIL_USER&&process.env.GMAIL_APP_PASSWORD) {
      try {
        const t = nodemailer.createTransport({ service:'gmail', auth:{ user:process.env.GMAIL_USER, pass:process.env.GMAIL_APP_PASSWORD } });
        await t.sendMail({ from:`"LMS" <${process.env.GMAIL_USER}>`, to:user.email, subject:'Password Reset', html:`<p>Reset your password: <a href="${url}">${url}</a></p><p>Expires in 10 minutes.</p>` });
      } catch(e){ user.resetPasswordToken=undefined; user.resetPasswordExpire=undefined; await user.save({validateBeforeSave:false}); return res.status(500).json({ success:false, message:'Email could not be sent' }); }
    }
    res.status(200).json({ success:true, message:'Reset email sent' });
  } catch(e){ res.status(500).json({ success:false, message:'Server error' }); }
});
router.post('/reset-password/:token', async (req,res) => {
  try {
    const hashed = crypto.createHash('sha256').update(req.params.token).digest('hex');
    const user = await User.findOne({ resetPasswordToken:hashed, resetPasswordExpire:{ $gt:Date.now() } });
    if (!user) return res.status(400).json({ success:false, message:'Invalid or expired token' });
    user.password=req.body.password; user.resetPasswordToken=undefined; user.resetPasswordExpire=undefined;
    await user.save();
    res.status(200).json({ success:true, message:'Password reset successful' });
  } catch(e){ res.status(500).json({ success:false, message:'Server error' }); }
});
module.exports = router;
EOF
echo -e "${GREEN}✅ backend/routes/auth + passwordReset${NC}"

# ── backend/routes/users.js ───────────────────────────────────────────────────
cat > backend/routes/users.js << 'EOF'
const express = require('express');
const router = express.Router();
const User = require('../models/user');
const Course = require('../models/course');
const { protect, authorize } = require('../middleware/auth');
router.get('/', protect, authorize('admin','super_admin'), async (req,res) => {
  try {
    const { role,search,courseId } = req.query;
    let q={};
    if (role) q.role=role;
    if (search) q.$or=[{name:{$regex:search,$options:'i'}},{email:{$regex:search,$options:'i'}}];
    if (req.user.role==='admin'&&req.user.organizationId) q.organizationId=req.user.organizationId;
    if (req.user.role==='admin') { if (!q.role) q.role={$ne:'super_admin'}; else if (q.role==='super_admin') return res.json({success:true,data:[]}); }
    let users = await User.find(q).select('-password').sort({createdAt:-1});
    if (courseId) { const c=await Course.findById(courseId); if(c){ const ids=c.enrollments.map(e=>e.userId.toString()); users=users.map(u=>({...u.toObject(),isEnrolled:ids.includes(u._id.toString())})); } }
    res.json({ success:true, data:users });
  } catch(e){ res.status(500).json({ success:false, message:e.message }); }
});
router.get('/:id', protect, authorize('admin','super_admin'), async (req,res) => {
  try { const u=await User.findById(req.params.id).select('-password'); if(!u) return res.status(404).json({success:false,message:'User not found'}); res.json({success:true,data:u}); }
  catch(e){ res.status(500).json({success:false,message:e.message}); }
});
router.post('/', protect, authorize('admin','super_admin'), async (req,res) => {
  try {
    const { name,email,password,role } = req.body;
    if (req.user.role==='admin'&&['admin','super_admin'].includes(role)) return res.status(403).json({success:false,message:'Admins can only create trainers/learners'});
    if (role==='super_admin'&&req.user.role!=='super_admin') return res.status(403).json({success:false,message:'Only super admins can create super admins'});
    if (await User.findOne({email})) return res.status(400).json({success:false,message:'User already exists'});
    const u=await User.create({name,email,password,role,organizationId:req.user.organizationId});
    const r=u.toObject(); delete r.password; res.status(201).json({success:true,data:r});
  } catch(e){ res.status(400).json({success:false,message:e.message}); }
});
router.put('/:id', protect, authorize('admin','super_admin'), async (req,res) => {
  try {
    const u=await User.findById(req.params.id); if(!u) return res.status(404).json({success:false,message:'User not found'});
    const { name,email,role,isActive } = req.body;
    if (role==='super_admin'&&req.user.role!=='super_admin') return res.status(403).json({success:false,message:'Only super admins can assign this role'});
    u.name=name||u.name; u.email=email||u.email; u.role=role||u.role;
    if (typeof isActive==='boolean') u.isActive=isActive;
    await u.save(); const r=u.toObject(); delete r.password; res.json({success:true,data:r});
  } catch(e){ res.status(400).json({success:false,message:e.message}); }
});
router.delete('/:id', protect, authorize('admin','super_admin'), async (req,res) => {
  try {
    const u=await User.findById(req.params.id); if(!u) return res.status(404).json({success:false,message:'Not found'});
    if (u._id.toString()===req.user.id) return res.status(400).json({success:false,message:'Cannot delete yourself'});
    if (u.role==='super_admin'&&req.user.role!=='super_admin') return res.status(403).json({success:false,message:'Only super admins can delete super admins'});
    await u.deleteOne(); res.json({success:true,data:{}});
  } catch(e){ res.status(500).json({success:false,message:e.message}); }
});
router.put('/:id/status', protect, authorize('admin','super_admin'), async (req,res) => {
  try {
    const t=await User.findById(req.params.id); if(!t) return res.status(404).json({success:false,message:'Not found'});
    if (t.role==='super_admin'&&req.user.role!=='super_admin') return res.status(403).json({success:false,message:'Only super admins can do this'});
    if (t._id.toString()===req.user.id) return res.status(400).json({success:false,message:'Cannot deactivate yourself'});
    const u=await User.findByIdAndUpdate(req.params.id,{isActive:req.body.isActive},{new:true}).select('-password');
    res.json({success:true,data:u});
  } catch(e){ res.status(500).json({success:false,message:e.message}); }
});
router.post('/import', protect, authorize('admin','super_admin'), async (req,res) => {
  try {
    const { users } = req.body; if(!users||!users.length) return res.status(400).json({success:false,message:'Provide users array'});
    const results={created:[],failed:[]};
    for (const d of users) {
      try {
        const { name,email,password,role='learner' } = d;
        if (!name||!email||!password){ results.failed.push({email:email||'unknown',reason:'Missing fields'}); continue; }
        if (req.user.role==='admin'&&['admin','super_admin'].includes(role)){ results.failed.push({email,reason:'Not allowed'}); continue; }
        if (await User.findOne({email})){ results.failed.push({email,reason:'Already exists'}); continue; }
        const u=await User.create({name,email,password,role,organizationId:req.user.organizationId,createdByAdmin:req.user.id});
        results.created.push({id:u._id,name:u.name,email:u.email,role:u.role});
      } catch(e){ results.failed.push({email:d.email||'unknown',reason:e.message}); }
    }
    res.json({success:true,data:results,message:`Created ${results.created.length}, failed ${results.failed.length}`});
  } catch(e){ res.status(500).json({success:false,message:e.message}); }
});
module.exports = router;
EOF
echo -e "${GREEN}✅ backend/routes/users.js${NC}"

# ── backend/routes/profile.js ─────────────────────────────────────────────────
cat > backend/routes/profile.js << 'EOF'
const express = require('express');
const router = express.Router();
const User = require('../models/user');
const { protect } = require('../middleware/auth');
router.get('/', protect, async (req,res) => { try { const u=await User.findById(req.user.id).select('-password'); res.json({success:true,data:u}); } catch(e){ res.status(500).json({success:false,message:e.message}); } });
router.put('/', protect, async (req,res) => {
  try {
    const { name,profilePhoto,emailAlertsEnabled } = req.body;
    const upd={}; if(name) upd.name=name; if(profilePhoto!==undefined) upd.profilePhoto=profilePhoto; if(typeof emailAlertsEnabled==='boolean') upd.emailAlertsEnabled=emailAlertsEnabled;
    const u=await User.findByIdAndUpdate(req.user.id,upd,{new:true}).select('-password');
    res.json({success:true,data:u});
  } catch(e){ res.status(500).json({success:false,message:e.message}); }
});
router.put('/password', protect, async (req,res) => {
  try {
    const { currentPassword,newPassword } = req.body;
    if (!currentPassword||!newPassword) return res.status(400).json({success:false,message:'Provide current and new password'});
    const u=await User.findById(req.user.id).select('+password');
    if (!await u.matchPassword(currentPassword)) return res.status(401).json({success:false,message:'Current password incorrect'});
    u.password=newPassword; await u.save();
    res.json({success:true,message:'Password updated'});
  } catch(e){ res.status(500).json({success:false,message:e.message}); }
});
router.post('/deactivate', protect, async (req,res) => {
  try {
    const u=await User.findById(req.user.id);
    if (u.createdByAdmin) return res.status(403).json({success:false,message:'Admin-created accounts cannot self-deactivate'});
    u.isActive=false; await u.save(); res.json({success:true,message:'Account deactivated'});
  } catch(e){ res.status(500).json({success:false,message:e.message}); }
});
module.exports = router;
EOF

# ── backend/routes/dashboard.js ───────────────────────────────────────────────
cat > backend/routes/dashboard.js << 'EOF'
const express = require('express');
const router = express.Router();
const { protect } = require('../middleware/auth');
const User = require('../models/user');
const Course = require('../models/course');
router.get('/stats', protect, async (req,res) => {
  try {
    const { role,id:uid,organizationId } = req.user;
    let stats={};
    if (role==='learner') {
      const enrolled=await Course.countDocuments({'enrollments.userId':uid});
      const completed=await Course.countDocuments({enrollments:{$elemMatch:{userId:uid,completed:true}}});
      stats={enrolledCourses:enrolled,completedCourses:completed,inProgressCourses:enrolled-completed,certificatesEarned:completed,progressPercentage:enrolled>0?Math.round(completed/enrolled*100):0,recentActivity:[]};
    } else if (role==='trainer') {
      const created=await Course.countDocuments({createdBy:uid});
      const courses=await Course.find({createdBy:uid});
      let learners=0,enr=0,comp=0;
      courses.forEach(c=>{ learners+=c.enrollments.length; enr+=c.enrollments.length; comp+=c.enrollments.filter(e=>e.completed).length; });
      stats={coursesCreated:created,totalLearners:learners,pendingAssessments:0,avgCompletionRate:enr>0?Math.round(comp/enr*100):0,recentActivity:[]};
    } else {
      const f=organizationId?{organizationId}:{};
      const totalUsers=await User.countDocuments(f);
      const [learners,trainers,admins,superAdmins]=await Promise.all([User.countDocuments({...f,role:'learner'}),User.countDocuments({...f,role:'trainer'}),User.countDocuments({...f,role:'admin'}),User.countDocuments({role:'super_admin'})]);
      const totalCourses=await Course.countDocuments(f);
      const courses=await Course.find(f);
      let enr=0,comp=0;
      courses.forEach(c=>{ enr+=c.enrollments.length; comp+=c.enrollments.filter(e=>e.completed).length; });
      stats={totalUsers,usersByRole:{learners,trainers,admins,superAdmins},activeCourses:totalCourses,totalCourses,totalEnrollments:enr,completionRate:enr>0?Math.round(comp/enr*100):0,totalOrganizations:1,systemHealth:{status:'healthy',uptime:'99.9%'},recentEnrollments:[]};
    }
    res.json({success:true,data:stats});
  } catch(e){ console.error(e); res.status(500).json({success:false,message:'Server Error'}); }
});
module.exports = router;
EOF
echo -e "${GREEN}✅ backend/routes/dashboard + profile${NC}"

# ── backend/routes/notifications.js ──────────────────────────────────────────
cat > backend/routes/notifications.js << 'EOF'
const express = require('express');
const router = express.Router();
const Notification = require('../models/notification');
const User = require('../models/user');
const { protect } = require('../middleware/auth');
const { sendNotificationEmail } = require('../utils/emailService');
router.get('/', protect, async (req,res) => {
  try {
    const { unreadOnly,type,limit=50 } = req.query;
    let q={recipient:req.user.id};
    if (unreadOnly==='true') q.read=false;
    if (type) q.type=type;
    const data=await Notification.find(q).sort({createdAt:-1}).limit(parseInt(limit));
    const unreadCount=await Notification.countDocuments({recipient:req.user.id,read:false});
    res.json({success:true,data,unreadCount});
  } catch(e){ res.status(500).json({success:false,message:e.message}); }
});
router.get('/count', protect, async (req,res) => {
  try { res.json({success:true,count:await Notification.countDocuments({recipient:req.user.id,read:false})}); }
  catch(e){ res.status(500).json({success:false,message:e.message}); }
});
router.put('/read-all', protect, async (req,res) => {
  try { await Notification.updateMany({recipient:req.user.id,read:false},{read:true}); res.json({success:true,message:'All read'}); }
  catch(e){ res.status(500).json({success:false,message:e.message}); }
});
router.put('/:id/read', protect, async (req,res) => {
  try {
    const n=await Notification.findOneAndUpdate({_id:req.params.id,recipient:req.user.id},{read:true},{new:true});
    if (!n) return res.status(404).json({success:false,message:'Not found'});
    res.json({success:true,data:n});
  } catch(e){ res.status(500).json({success:false,message:e.message}); }
});
router.delete('/:id', protect, async (req,res) => {
  try {
    const n=await Notification.findOneAndDelete({_id:req.params.id,recipient:req.user.id});
    if (!n) return res.status(404).json({success:false,message:'Not found'});
    res.json({success:true,data:{}});
  } catch(e){ res.status(500).json({success:false,message:e.message}); }
});
const createNotification = async (recipientId,type,title,message,link=null,emailData=null) => {
  try {
    const n=await Notification.create({recipient:recipientId,type,title,message,link});
    const u=await User.findById(recipientId);
    if (u&&u.emailAlertsEnabled) { const sent=await sendNotificationEmail(u,type,emailData||{title,message}); if(sent){n.emailSent=true;await n.save();} }
    return n;
  } catch(e){ console.error('Notification error:',e.message); return null; }
};
module.exports = router;
module.exports.createNotification = createNotification;
EOF

# ── backend/routes/siteSettings.js ───────────────────────────────────────────
cat > backend/routes/siteSettings.js << 'EOF'
const express = require('express');
const router = express.Router();
const SiteSettings = require('../models/siteSettings');
const { protect, authorize } = require('../middleware/auth');
router.get('/', async (req,res) => { try { res.json({success:true,data:await SiteSettings.getSettings()}); } catch(e){ res.status(500).json({success:false,message:'Server error'}); } });
router.put('/', protect, authorize('super_admin'), async (req,res) => {
  try {
    let s=await SiteSettings.findOne(); if(!s) s=new SiteSettings({});
    const { companyName,tagline,primaryColor,secondaryColor,logoUrl } = req.body;
    if (companyName!==undefined) s.companyName=companyName; if (tagline!==undefined) s.tagline=tagline;
    if (primaryColor!==undefined) s.primaryColor=primaryColor; if (secondaryColor!==undefined) s.secondaryColor=secondaryColor;
    if (logoUrl!==undefined) s.logoUrl=logoUrl;
    s.updatedBy=req.user.id; await s.save();
    res.json({success:true,data:s});
  } catch(e){ res.status(500).json({success:false,message:'Server error'}); }
});
module.exports = router;
EOF

# ── backend/routes/learningPolicies.js ───────────────────────────────────────
cat > backend/routes/learningPolicies.js << 'EOF'
const express = require('express');
const router = express.Router();
const LearningPolicy = require('../models/learningPolicy');
const { protect, authorize } = require('../middleware/auth');
const DEFAULTS = [
  {name:'Course Completion Deadline',description:'Days to complete after enrollment',value:'30',type:'number',enabled:true},
  {name:'Passing Score',description:'Minimum score to pass',value:'70',type:'number',enabled:true},
  {name:'Certificate Auto-Generation',description:'Auto-generate certificates on completion',value:'true',type:'boolean',enabled:true},
  {name:'Allow Course Retakes',description:'Allow learners to retake courses',value:'true',type:'boolean',enabled:true},
  {name:'Max Quiz Attempts',description:'Maximum quiz attempts allowed',value:'3',type:'number',enabled:true},
  {name:'Mandatory Course Order',description:'Must complete lessons sequentially',value:'false',type:'boolean',enabled:true},
  {name:'Email Notifications',description:'Send email notifications',value:'true',type:'boolean',enabled:true},
  {name:'Show Progress Percentage',description:'Show progress on cards',value:'true',type:'boolean',enabled:true},
  {name:'User Registration Disabled',description:'Disable new user registrations',value:'false',type:'boolean',enabled:true},
  {name:'Minimum Quiz Pass Percentage',description:'Minimum passing percentage for quizzes',value:'50',type:'number',enabled:true},
];
router.get('/', protect, async (req,res) => {
  try {
    let policies=await LearningPolicy.find().sort({name:1});
    if (policies.length===0) { await LearningPolicy.insertMany(DEFAULTS); policies=await LearningPolicy.find().sort({name:1}); }
    res.json({success:true,data:policies});
  } catch(e){ res.status(500).json({success:false,message:'Server error'}); }
});
router.put('/', protect, authorize('super_admin'), async (req,res) => {
  try {
    const { policies } = req.body;
    if (!policies||!Array.isArray(policies)) return res.status(400).json({success:false,message:'Provide policies array'});
    await Promise.all(policies.map(p=>LearningPolicy.findByIdAndUpdate(p._id,{value:p.value,enabled:p.enabled,updatedBy:req.user.id,updatedAt:new Date()},{new:true})));
    res.json({success:true,data:await LearningPolicy.find().sort({name:1})});
  } catch(e){ res.status(500).json({success:false,message:'Server error'}); }
});
module.exports = router;
EOF
echo -e "${GREEN}✅ backend/routes/siteSettings + learningPolicies + notifications${NC}"

# ── backend/routes/certificates.js ───────────────────────────────────────────
cat > backend/routes/certificates.js << 'EOF'
const express = require('express');
const router = express.Router();
const Certificate = require('../models/certificate');
router.get('/verify/:id', async (req,res) => {
  try {
    const cert=await Certificate.findOne({certificateId:req.params.id}).populate('user','name email').populate({path:'course',select:'title createdBy',populate:{path:'createdBy',select:'name'}});
    if (!cert) return res.status(404).json({success:false,message:'Certificate not found'});
    res.json({success:true,data:{certificateId:cert.certificateId,userName:cert.user?.name,userEmail:cert.user?.email,courseTitle:cert.course?.title,instructorName:cert.course?.createdBy?.name||'LMS Platform',completedAt:cert.issueDate?new Date(cert.issueDate).toLocaleDateString('en-US',{year:'numeric',month:'long',day:'numeric'}):'Unknown',isValid:true}});
  } catch(e){ res.status(500).json({success:false,message:e.message}); }
});
module.exports = router;
EOF

# ── backend/routes/articles.js ───────────────────────────────────────────────
cat > backend/routes/articles.js << 'EOF'
const express = require('express');
const router = express.Router();
const Article = require('../models/article');
const User = require('../models/user');
const { protect, authorize } = require('../middleware/auth');
router.get('/meta/categories', protect, async (req,res) => { try { res.json({success:true,data:await Article.distinct('category')}); } catch(e){ res.status(500).json({success:false,message:e.message}); } });
router.get('/meta/tags', protect, async (req,res) => { try { res.json({success:true,data:await Article.distinct('tags')}); } catch(e){ res.status(500).json({success:false,message:e.message}); } });
router.get('/', protect, async (req,res) => {
  try {
    const { category,tag,status,search,savedOnly } = req.query;
    let q={};
    if (req.user.role==='learner') q.status='published'; else if (status) q.status=status;
    if (category) q.category=category;
    if (tag) q.tags=tag;
    if (search) q.$or=[{title:{$regex:search,$options:'i'}},{content:{$regex:search,$options:'i'}}];
    let articles=await Article.find(q).populate('author','name').sort({createdAt:-1});
    const u=await User.findById(req.user.id);
    const savedIds=u.savedArticles?u.savedArticles.map(id=>id.toString()):[];
    if (savedOnly==='true') articles=articles.filter(a=>savedIds.includes(a._id.toString()));
    const data=articles.map(a=>({...a.toObject(),isSaved:savedIds.includes(a._id.toString())}));
    res.json({success:true,data});
  } catch(e){ res.status(500).json({success:false,message:e.message}); }
});
router.get('/:id', protect, async (req,res) => {
  try {
    const a=await Article.findById(req.params.id).populate('author','name email');
    if (!a) return res.status(404).json({success:false,message:'Article not found'});
    if (req.user.role==='learner'&&a.status!=='published') return res.status(404).json({success:false,message:'Not found'});
    const u=await User.findById(req.user.id);
    const isSaved=u.savedArticles&&u.savedArticles.some(id=>id.toString()===a._id.toString());
    res.json({success:true,data:{...a.toObject(),isSaved}});
  } catch(e){ res.status(500).json({success:false,message:e.message}); }
});
router.post('/', protect, authorize('trainer','admin','super_admin'), async (req,res) => {
  try {
    const { title,content,category,tags,status } = req.body;
    const a=await Article.create({title,content,category:category||'General',tags:tags||[],status:status||'draft',author:req.user.id});
    res.status(201).json({success:true,data:a});
  } catch(e){ res.status(400).json({success:false,message:e.message}); }
});
router.put('/:id', protect, authorize('trainer','admin','super_admin'), async (req,res) => {
  try {
    let a=await Article.findById(req.params.id);
    if (!a) return res.status(404).json({success:false,message:'Not found'});
    if (req.user.role==='trainer'&&a.author.toString()!==req.user.id) return res.status(403).json({success:false,message:'Not authorized'});
    a=await Article.findByIdAndUpdate(req.params.id,req.body,{new:true,runValidators:true}).populate('author','name');
    res.json({success:true,data:a});
  } catch(e){ res.status(400).json({success:false,message:e.message}); }
});
router.delete('/:id', protect, authorize('trainer','admin','super_admin'), async (req,res) => {
  try {
    const a=await Article.findById(req.params.id);
    if (!a) return res.status(404).json({success:false,message:'Not found'});
    if (req.user.role==='trainer'&&a.author.toString()!==req.user.id) return res.status(403).json({success:false,message:'Not authorized'});
    await a.deleteOne(); res.json({success:true,data:{}});
  } catch(e){ res.status(500).json({success:false,message:e.message}); }
});
router.put('/:id/save', protect, async (req,res) => {
  try {
    const a=await Article.findById(req.params.id);
    if (!a) return res.status(404).json({success:false,message:'Not found'});
    const u=await User.findById(req.user.id);
    const idx=u.savedArticles.findIndex(id=>id.toString()===req.params.id);
    if (idx>-1) { u.savedArticles.splice(idx,1); await u.save(); res.json({success:true,message:'Removed from saved',isSaved:false}); }
    else { u.savedArticles.push(req.params.id); await u.save(); res.json({success:true,message:'Saved',isSaved:true}); }
  } catch(e){ res.status(500).json({success:false,message:e.message}); }
});
module.exports = router;
EOF
echo -e "${GREEN}✅ backend/routes/articles + certificates${NC}"

# ── backend/routes/analytics.js ──────────────────────────────────────────────
cat > backend/routes/analytics.js << 'EOF'
const express = require('express');
const router = express.Router();
const Course = require('../models/course');
const User = require('../models/user');
const { protect, authorize } = require('../middleware/auth');
router.get('/learner', protect, authorize('learner'), async (req,res) => {
  try {
    const uid=req.user.id;
    const courses=await Course.find({'enrollments.userId':uid});
    let tq=0,pq=0,ta=0,pa=0,tqs=0,tas=0,comp=0,prog=0;
    const courseAnalytics=courses.map(c=>{
      const e=c.enrollments.find(e=>e.userId.toString()===uid); if(!e) return null;
      const cq=e.quizResults.length,cpq=e.quizResults.filter(q=>q.isPassed).length;
      const ca=e.assessmentResults.length,cpa=e.assessmentResults.filter(a=>a.isPassed).length;
      const qscores=e.quizResults.map(q=>q.bestScore||0),aqavg=qscores.length>0?qscores.reduce((a,b)=>a+b,0)/qscores.length:0;
      const ascores=e.assessmentResults.filter(a=>a.score!==undefined).map(a=>a.score),asavg=ascores.length>0?ascores.reduce((a,b)=>a+b,0)/ascores.length:0;
      tq+=cq;pq+=cpq;ta+=ca;pa+=cpa;tqs+=aqavg*cq;tas+=asavg*ca;prog+=e.progress||0;if(e.completed)comp++;
      return {courseId:c._id,courseTitle:c.title,progress:e.progress||0,completed:e.completed||false,enrolledAt:e.enrolledAt,deadline:e.deadline,isMandatory:e.isMandatory,quizzes:{total:cq,passed:cpq,averageScore:Math.round(aqavg*100)/100},assessments:{total:ca,passed:cpa,averageScore:Math.round(asavg*100)/100}};
    }).filter(Boolean);
    res.json({success:true,data:{overall:{totalCourses:courses.length,completedCourses:comp,inProgressCourses:courses.length-comp,averageProgress:courses.length>0?Math.round(prog/courses.length):0,quizzes:{total:tq,passed:pq,averageScore:tq>0?Math.round(tqs/tq*100)/100:0},assessments:{total:ta,passed:pa,averageScore:ta>0?Math.round(tas/ta*100)/100:0}},courses:courseAnalytics}});
  } catch(e){ res.status(500).json({success:false,message:e.message}); }
});
router.get('/trainer', protect, authorize('trainer'), async (req,res) => {
  try {
    const courses=await Course.find({createdBy:req.user.id}).populate('enrollments.userId','name email');
    let enr=0,comp=0,qscores=[],ascores=[],pending=0,appeals=0;
    const ca=courses.map(c=>{
      const e=c.enrollments.length,cm=c.enrollments.filter(x=>x.completed).length;
      let cqs=[],cas=[],cp=0,capp=0;
      c.enrollments.forEach(en=>{
        en.quizResults.forEach(q=>{ if(q.bestScore!==undefined){cqs.push(q.bestScore);qscores.push(q.bestScore);} if(q.appeal?.status==='pending'){capp++;appeals++;} });
        en.assessmentResults.forEach(a=>{ if(a.score!==undefined){cas.push(a.score);ascores.push(a.score);} if(a.status==='submitted'){cp++;pending++;} if(a.appeal?.status==='pending'){capp++;appeals++;} });
      });
      enr+=e;comp+=cm;
      return {courseId:c._id,courseTitle:c.title,status:c.status,enrollments:e,completions:cm,completionRate:e>0?Math.round(cm/e*100):0,averageQuizScore:cqs.length>0?Math.round(cqs.reduce((a,b)=>a+b,0)/cqs.length*100)/100:0,averageAssessmentScore:cas.length>0?Math.round(cas.reduce((a,b)=>a+b,0)/cas.length*100)/100:0,pendingSubmissions:cp,pendingAppeals:capp};
    });
    res.json({success:true,data:{overall:{totalCourses:courses.length,publishedCourses:courses.filter(c=>c.status==='published').length,totalEnrollments:enr,totalCompletions:comp,overallCompletionRate:enr>0?Math.round(comp/enr*100):0,averageQuizScore:qscores.length>0?Math.round(qscores.reduce((a,b)=>a+b,0)/qscores.length*100)/100:0,averageAssessmentScore:ascores.length>0?Math.round(ascores.reduce((a,b)=>a+b,0)/ascores.length*100)/100:0,pendingSubmissions:pending,pendingAppeals:appeals},courses:ca}});
  } catch(e){ res.status(500).json({success:false,message:e.message}); }
});
router.get('/admin', protect, authorize('admin','super_admin'), async (req,res) => {
  try {
    const courses=await Course.find(req.query.courseId?{_id:req.query.courseId}:{}).populate('createdBy','name email').populate('enrollments.userId','name email');
    const users=await User.find().select('-password');
    const userStats={total:users.length,byRole:{learners:users.filter(u=>u.role==='learner').length,trainers:users.filter(u=>u.role==='trainer').length,admins:users.filter(u=>u.role==='admin').length,superAdmins:users.filter(u=>u.role==='super_admin').length},active:users.filter(u=>u.isActive).length,inactive:users.filter(u=>!u.isActive).length};
    let enr=0,comp=0,qsc=[],asc=[];
    const cd=courses.map(c=>{
      const e=c.enrollments.length,cm=c.enrollments.filter(x=>x.completed).length;
      let cqs=[],cas=[];
      c.enrollments.forEach(en=>{ en.quizResults.forEach(q=>{ if(q.bestScore!==undefined){cqs.push(q.bestScore);qsc.push(q.bestScore);} }); en.assessmentResults.forEach(a=>{ if(a.score!==undefined){cas.push(a.score);asc.push(a.score);} }); });
      enr+=e;comp+=cm;
      return {courseId:c._id,courseTitle:c.title,createdBy:c.createdBy?.name||'Unknown',status:c.status,enrollments:e,completions:cm,completionRate:e>0?Math.round(cm/e*100):0,averageQuizScore:cqs.length>0?Math.round(cqs.reduce((a,b)=>a+b,0)/cqs.length*100)/100:0,averageAssessmentScore:cas.length>0?Math.round(cas.reduce((a,b)=>a+b,0)/cas.length*100)/100:0};
    });
    res.json({success:true,data:{users:userStats,courses:{total:courses.length,byStatus:{draft:courses.filter(c=>c.status==='draft').length,published:courses.filter(c=>c.status==='published').length,archived:courses.filter(c=>c.status==='archived').length},totalEnrollments:enr,totalCompletions:comp,overallCompletionRate:enr>0?Math.round(comp/enr*100):0,averageQuizScore:qsc.length>0?Math.round(qsc.reduce((a,b)=>a+b,0)/qsc.length*100)/100:0,averageAssessmentScore:asc.length>0?Math.round(asc.reduce((a,b)=>a+b,0)/asc.length*100)/100:0},courseDetails:cd}});
  } catch(e){ res.status(500).json({success:false,message:e.message}); }
});
module.exports = router;
EOF
echo -e "${GREEN}✅ backend/routes/analytics${NC}"

# ── backend/routes/backup.js ──────────────────────────────────────────────────
cat > backend/routes/backup.js << 'EOF'
const express = require('express');
const router = express.Router();
const mongoose = require('mongoose');
const fs = require('fs');
const path = require('path');
const { protect, authorize } = require('../middleware/auth');
router.post('/', protect, authorize('super_admin'), async (req,res) => {
  try {
    const dir=path.join(__dirname,'../backups');
    if (!fs.existsSync(dir)) fs.mkdirSync(dir,{recursive:true});
    const ts=new Date().toISOString().replace(/[:.]/g,'-').slice(0,19);
    const file=path.join(dir,`backup_${ts}.json`);
    const cols=await mongoose.connection.db.listCollections().toArray();
    const backup={createdAt:new Date().toISOString(),createdBy:req.user.id,collections:{}};
    for (const col of cols) { backup.collections[col.name]=await mongoose.connection.db.collection(col.name).find({}).toArray(); }
    fs.writeFileSync(file,JSON.stringify(backup,null,2));
    const size=(fs.statSync(file).size/(1024*1024)).toFixed(2);
    res.json({success:true,message:'Backup created',data:{filename:`backup_${ts}.json`,size:`${size} MB`,createdAt:backup.createdAt,collectionsCount:cols.length}});
  } catch(e){ res.status(500).json({success:false,message:e.message}); }
});
router.get('/', protect, authorize('super_admin'), async (req,res) => {
  try {
    const dir=path.join(__dirname,'../backups');
    if (!fs.existsSync(dir)) return res.json({success:true,data:[]});
    const files=fs.readdirSync(dir).filter(f=>f.endsWith('.json')).map(f=>{ const s=fs.statSync(path.join(dir,f)); return {filename:f,size:`${(s.size/(1024*1024)).toFixed(2)} MB`,createdAt:s.birthtime}; }).sort((a,b)=>new Date(b.createdAt)-new Date(a.createdAt));
    res.json({success:true,data:files});
  } catch(e){ res.status(500).json({success:false,message:e.message}); }
});
router.get('/:filename', protect, authorize('super_admin'), async (req,res) => {
  try {
    const f=path.join(__dirname,'../backups',req.params.filename);
    if (!fs.existsSync(f)) return res.status(404).json({success:false,message:'Not found'});
    res.download(f);
  } catch(e){ res.status(500).json({success:false,message:e.message}); }
});
router.delete('/:filename', protect, authorize('super_admin'), async (req,res) => {
  try {
    const f=path.join(__dirname,'../backups',req.params.filename);
    if (!fs.existsSync(f)) return res.status(404).json({success:false,message:'Not found'});
    fs.unlinkSync(f); res.json({success:true,message:'Deleted'});
  } catch(e){ res.status(500).json({success:false,message:e.message}); }
});
module.exports = router;
EOF
echo -e "${GREEN}✅ backend/routes/backup${NC}"

# ── backend/routes/course.js ──────────────────────────────────────────────────
# (Full course route - truncated here for readability, written in full below)
cat > backend/routes/course.js << 'COURSEOF'
const express = require('express');
const router = express.Router();
const Course = require('../models/course');
const User = require('../models/user');
const Certificate = require('../models/certificate');
const crypto = require('crypto');
const { protect, authorize } = require('../middleware/auth');
const { sendNotificationEmail } = require('../utils/emailService');

router.get('/', protect, async (req,res) => {
  try {
    const { status,category,search } = req.query;
    let q={};
    if (status) q.status=status;
    if (req.user.role==='learner') q.status='published';
    if (category) q.category=category;
    if (search) q.title={$regex:search,$options:'i'};
    if (req.user.role==='trainer') q.createdBy=req.user.id;
    const courses=await Course.find(q).populate('createdBy','name email').populate('enrollments.userId','name email').sort({createdAt:-1});
    const data=courses.map(c=>{
      const obj=c.toObject();
      obj.enrolledCount=c.enrollments.length; obj.totalModules=c.modules.length;
      const enroll=c.enrollments.find(e=>e.userId?._id?.toString()===req.user.id||e.userId?.toString()===req.user.id);
      obj.isEnrolled=!!enroll; obj.progress=enroll?enroll.progress:0; obj.deadline=enroll?enroll.deadline:null; obj.isMandatory=enroll?enroll.isMandatory:false;
      const canSee=obj.isEnrolled||['admin','super_admin'].includes(req.user.role)||c.createdBy?._id?.toString()===req.user.id||c.createdBy?.toString()===req.user.id;
      if (!canSee&&obj.modules) obj.modules=obj.modules.map(m=>({...m,lessons:(m.lessons||[]).map(l=>{ const x={...l}; if(x.type==='quiz') delete x.questions; else delete x.content; return x; })}));
      if (!['trainer','admin','super_admin'].includes(req.user.role)) delete obj.enrollments;
      return obj;
    });
    res.json({success:true,data});
  } catch(e){ res.status(500).json({success:false,message:e.message}); }
});

router.get('/enrolled', protect, async (req,res) => {
  try {
    const { completedOnly } = req.query;
    const courses=await Course.find({'enrollments.userId':req.user.id}).populate('createdBy','name');
    let data=courses.map(c=>{
      const obj=c.toObject();
      const e=c.enrollments.find(e=>e.userId.toString()===req.user.id);
      obj.progress=e?e.progress:0; obj.completed=e?e.completed:false; obj.enrolledAt=e?e.enrolledAt:null; obj.totalModules=c.modules.length;
      delete obj.enrollments; return obj;
    });
    if (completedOnly==='true') data=data.filter(c=>(c.completed||c.progress===100)&&c.certificateEnabled!==false);
    res.json({success:true,data});
  } catch(e){ res.status(500).json({success:false,message:e.message}); }
});

router.get('/appeals/manage', protect, authorize('trainer','admin','super_admin'), async (req,res) => {
  try {
    const q=req.user.role==='trainer'?{createdBy:req.user.id}:{};
    const courses=await Course.find(q).populate('enrollments.userId','name email');
    const appeals=[];
    courses.forEach(c=>{ c.enrollments.forEach(e=>{ e.quizResults.forEach(qr=>{ if(qr.appeal&&qr.appeal.status!=='none') appeals.push({courseId:c._id,courseTitle:c.title,userId:e.userId._id,userName:e.userId.name,userEmail:e.userId.email,lessonId:qr.lessonId,appeal:qr.appeal,bestScore:qr.bestScore,attempts:qr.attempts.length,type:'quiz'}); }); e.assessmentResults?.forEach(ar=>{ if(ar.appeal&&ar.appeal.status!=='none') appeals.push({courseId:c._id,courseTitle:c.title,userId:e.userId._id,userName:e.userId.name,userEmail:e.userId.email,lessonId:ar.lessonId,appeal:ar.appeal,score:ar.score,submissionFile:ar.submissionFile,type:'assessment'}); }); }); });
    res.json({success:true,data:appeals});
  } catch(e){ res.status(500).json({success:false,message:e.message}); }
});

router.get('/appeals/my', protect, authorize('learner'), async (req,res) => {
  try {
    const courses=await Course.find({'enrollments.userId':req.user.id});
    const appeals=[];
    courses.forEach(c=>{ const e=c.enrollments.find(e=>e.userId.toString()===req.user.id); if(!e) return; e.quizResults.forEach(qr=>{ if(qr.appeal&&qr.appeal.status!=='none') appeals.push({courseId:c._id,courseTitle:c.title,lessonId:qr.lessonId,appeal:qr.appeal,bestScore:qr.bestScore,attempts:qr.attempts?.length||0,type:'quiz'}); }); e.assessmentResults.forEach(ar=>{ if(ar.appeal&&ar.appeal.status!=='none') appeals.push({courseId:c._id,courseTitle:c.title,lessonId:ar.lessonId,appeal:ar.appeal,score:ar.score,type:'assessment'}); }); });
    res.json({success:true,data:appeals});
  } catch(e){ res.status(500).json({success:false,message:e.message}); }
});

router.get('/assessments/manage', protect, authorize('trainer','admin','super_admin'), async (req,res) => {
  try {
    const courses=await Course.find(req.user.role==='trainer'?{createdBy:req.user.id}:{}).populate('enrollments.userId','name email');
    const all=[];
    courses.forEach(c=>{ c.enrollments.forEach(e=>{ e.assessmentResults.forEach(r=>{ all.push({courseId:c._id,courseTitle:c.title,userId:e.userId._id,userName:e.userId.name,userEmail:e.userId.email,lessonId:r.lessonId,submissionFile:r.submissionFile,score:r.score,status:r.status,feedback:r.feedback,date:r.submissionDate||r.date,appeal:r.appeal}); }); }); });
    all.sort((a,b)=>new Date(b.date)-new Date(a.date));
    res.json({success:true,data:all});
  } catch(e){ res.status(500).json({success:false,message:e.message}); }
});

router.get('/assessments/my', protect, authorize('learner'), async (req,res) => {
  try {
    const courses=await Course.find({'enrollments.userId':req.user.id});
    const all=[];
    courses.forEach(c=>{ const e=c.enrollments.find(e=>e.userId.toString()===req.user.id); if(e?.assessmentResults) e.assessmentResults.forEach(r=>{ all.push({courseId:c._id,courseTitle:c.title,lessonId:r.lessonId,submissionFile:r.submissionFile,score:r.score,status:r.status,feedback:r.feedback,date:r.submissionDate||r.date,appeal:r.appeal}); }); });
    all.sort((a,b)=>new Date(b.date)-new Date(a.date));
    res.json({success:true,data:all});
  } catch(e){ res.status(500).json({success:false,message:e.message}); }
});

router.get('/:id', protect, async (req,res) => {
  try {
    const c=await Course.findById(req.params.id).populate('createdBy','name email');
    if (!c) return res.status(404).json({success:false,message:'Course not found'});
    const obj=c.toObject();
    const e=c.enrollments.find(e=>e.userId.toString()===req.user.id);
    obj.isEnrolled=!!e; obj.progress=e?e.progress:0; obj.completedLessons=e?e.completedLessons:[]; obj.quizResults=e?e.quizResults:[]; obj.assessmentResults=e?e.assessmentResults:[]; obj.deadline=e?e.deadline:null; obj.isMandatory=e?e.isMandatory:false;
    const canSee=obj.isEnrolled||['admin','super_admin'].includes(req.user.role)||c.createdBy?._id?.toString()===req.user.id||c.createdBy?.toString()===req.user.id;
    if (!canSee&&obj.modules) obj.modules=obj.modules.map(m=>({...m,lessons:(m.lessons||[]).map(l=>{ const x={...l}; if(x.type==='quiz') delete x.questions; else delete x.content; return x; })}));
    res.json({success:true,data:obj});
  } catch(e){ res.status(500).json({success:false,message:e.message}); }
});

router.post('/', protect, authorize('trainer','admin','super_admin'), async (req,res) => {
  try {
    req.body.createdBy=req.user.id; req.body.organizationId=req.user.organizationId;
    if (req.body.modules&&Array.isArray(req.body.modules)) req.body.modules=req.body.modules.filter(m=>m.title?.trim()).map(m=>({...m,lessons:(m.lessons||[]).filter(l=>l.title?.trim())}));
    const c=await Course.create(req.body);
    res.status(201).json({success:true,data:c});
  } catch(e){ res.status(400).json({success:false,message:e.message}); }
});

router.put('/:id', protect, authorize('trainer','admin','super_admin'), async (req,res) => {
  try {
    let c=await Course.findById(req.params.id); if(!c) return res.status(404).json({success:false,message:'Not found'});
    if (req.user.role==='trainer'&&c.createdBy.toString()!==req.user.id) return res.status(403).json({success:false,message:'Not authorized'});
    c=await Course.findByIdAndUpdate(req.params.id,req.body,{new:true,runValidators:true});
    res.json({success:true,data:c});
  } catch(e){ res.status(400).json({success:false,message:e.message}); }
});

router.put('/:id/publish', protect, authorize('trainer','admin','super_admin'), async (req,res) => {
  try {
    let c=await Course.findById(req.params.id); if(!c) return res.status(404).json({success:false,message:'Not found'});
    if (req.user.role==='trainer'&&c.createdBy.toString()!==req.user.id) return res.status(403).json({success:false,message:'Not authorized'});
    c=await Course.findByIdAndUpdate(req.params.id,{status:'published'},{new:true}).populate('createdBy','name email');
    res.json({success:true,data:c,message:'Course published'});
  } catch(e){ res.status(400).json({success:false,message:e.message}); }
});

router.delete('/:id', protect, authorize('trainer','admin','super_admin'), async (req,res) => {
  try {
    const c=await Course.findById(req.params.id); if(!c) return res.status(404).json({success:false,message:'Not found'});
    if (req.user.role==='trainer'&&c.createdBy.toString()!==req.user.id) return res.status(403).json({success:false,message:'Not authorized'});
    await c.deleteOne(); res.json({success:true,data:{}});
  } catch(e){ res.status(500).json({success:false,message:e.message}); }
});

router.post('/:id/enroll', protect, authorize('learner'), async (req,res) => {
  try {
    const c=await Course.findById(req.params.id); if(!c) return res.status(404).json({success:false,message:'Not found'});
    if (c.enrollments.find(e=>e.userId.toString()===req.user.id)) return res.status(400).json({success:false,message:'Already enrolled'});
    c.enrollments.push({userId:req.user.id}); await c.save();
    res.json({success:true,message:'Enrolled successfully'});
  } catch(e){ res.status(500).json({success:false,message:e.message}); }
});

router.post('/:id/manual-enroll', protect, authorize('admin','super_admin'), async (req,res) => {
  try {
    const { userIds,deadline,deadlineDays,isMandatory=true } = req.body;
    if (!userIds||!userIds.length) return res.status(400).json({success:false,message:'Provide user IDs'});
    const c=await Course.findById(req.params.id); if(!c) return res.status(404).json({success:false,message:'Not found'});
    let dl=null;
    if (deadline) dl=new Date(deadline);
    else if (deadlineDays&&deadlineDays>=1) { dl=new Date(); dl.setDate(dl.getDate()+parseInt(deadlineDays)); }
    const results={enrolled:[],alreadyEnrolled:[],failed:[]};
    for (const uid of userIds) {
      try {
        if (c.enrollments.find(e=>e.userId.toString()===uid)) { results.alreadyEnrolled.push(uid); continue; }
        c.enrollments.push({userId:uid,deadline:dl,isMandatory,enrolledBy:req.user.id}); results.enrolled.push(uid);
      } catch(e){ results.failed.push({userId:uid,reason:e.message}); }
    }
    await c.save();
    res.json({success:true,data:results,deadline:dl,message:`Enrolled ${results.enrolled.length}, already enrolled ${results.alreadyEnrolled.length}, failed ${results.failed.length}`});
    const { createNotification } = require('./notifications');
    setImmediate(async()=>{ for(const uid of results.enrolled){ try { await createNotification(uid,'enrollment',`Enrolled in: ${c.title}`,`You have been enrolled in "${c.title}".${dl?` Deadline: ${dl.toLocaleDateString()}.`:''} ${isMandatory?'Mandatory.':''}`,`/courses/${c._id}`); const u=await User.findById(uid); if(u) await sendNotificationEmail(u,'enrollment',{courseName:c.title,deadline:dl,isMandatory}); } catch(e){ console.error(e.message); } } });
  } catch(e){ res.status(500).json({success:false,message:e.message}); }
});

router.put('/:id/progress', protect, async (req,res) => {
  try {
    const { lessonId,progress } = req.body;
    const c=await Course.findById(req.params.id); if(!c) return res.status(404).json({success:false,message:'Not found'});
    const e=c.enrollments.find(e=>e.userId.toString()===req.user.id); if(!e) return res.status(400).json({success:false,message:'Not enrolled'});
    if (lessonId&&!e.completedLessons.includes(lessonId)) e.completedLessons.push(lessonId);
    if (progress!==undefined) e.progress=Math.round(progress);
    if (e.progress>=100) { e.completed=true; e.completedAt=new Date(); }
    await c.save(); res.json({success:true,data:e});
  } catch(e){ res.status(500).json({success:false,message:e.message}); }
});

router.post('/:id/quiz/:lessonId/submit', protect, async (req,res) => {
  try {
    const { answers } = req.body; const lid=req.params.lessonId;
    const c=await Course.findById(req.params.id); if(!c) return res.status(404).json({success:false,message:'Not found'});
    const e=c.enrollments.find(e=>e.userId.toString()===req.user.id); if(!e) return res.status(400).json({success:false,message:'Not enrolled'});
    let tgt; c.modules.some(m=>{ const f=m.lessons.find(l=>l._id.toString()===lid); if(f){tgt=f;return true;} });
    if (!tgt||tgt.type!=='quiz') return res.status(404).json({success:false,message:'Quiz not found'});
    let qr=e.quizResults.find(r=>r.lessonId===lid);
    if (!qr) { e.quizResults.push({lessonId:lid,attempts:[],bestScore:0,isPassed:false}); qr=e.quizResults[e.quizResults.length-1]; }
    let maxA=tgt.maxAttempts||0; if(qr.appeal?.status==='approved') maxA+=3;
    if (maxA>0&&qr.attempts.length>=maxA) return res.status(400).json({success:false,message:'Max attempts reached'});
    let score=0,total=0;
    tgt.questions.forEach((q,i)=>{ total+=q.points||1; if(answers[i]!==undefined&&parseInt(answers[i])===q.correctAnswer) score+=q.points||1; });
    const pct=total>0?Math.round((score/total)*100*100)/100:0;
    const passed=pct>=(tgt.passingPercentage||70);
    qr.attempts.push({score,totalPoints:total,percentage:pct,passed});
    if (pct>qr.bestScore) qr.bestScore=pct;
    if (passed) { qr.isPassed=true; if(!e.completedLessons.includes(lid)) e.completedLessons.push(lid); }
    const total2=c.modules.reduce((a,m)=>a+m.lessons.length,0);
    if (total2>0) e.progress=Math.round(e.completedLessons.length/total2*100);
    if (e.progress>=100) { e.completed=true; e.completedAt=new Date(); }
    await c.save();
    res.json({success:true,data:{passed,score,totalPoints:total,percentage:pct,attemptsLeft:tgt.maxAttempts>0?Math.max(0,tgt.maxAttempts-qr.attempts.length):null,bestScore:qr.bestScore,attempts:qr.attempts.length,isCompleted:e.completed,appealStatus:qr.appeal?.status||'none'}});
  } catch(e){ res.status(500).json({success:false,message:e.message}); }
});

router.post('/:id/quiz/:lessonId/appeal', protect, authorize('learner'), async (req,res) => {
  try {
    const lid=req.params.lessonId;
    const c=await Course.findById(req.params.id); if(!c) return res.status(404).json({success:false,message:'Not found'});
    const e=c.enrollments.find(e=>e.userId.toString()===req.user.id); if(!e) return res.status(400).json({success:false,message:'Not enrolled'});
    const qr=e.quizResults.find(r=>r.lessonId===lid); if(!qr) return res.status(404).json({success:false,message:'Quiz not found'});
    if (qr.appeal&&qr.appeal.status==='pending') return res.status(400).json({success:false,message:'Appeal already pending'});
    qr.appeal={status:'pending',reason:req.body.reason,date:new Date()};
    await c.save(); res.json({success:true,data:qr.appeal});
  } catch(e){ res.status(500).json({success:false,message:e.message}); }
});

router.put('/:id/quiz/:lessonId/appeal/:userId', protect, authorize('trainer','admin','super_admin'), async (req,res) => {
  try {
    const { status,comment } = req.body; const { id,lessonId,userId } = req.params;
    const c=await Course.findById(id); if(!c) return res.status(404).json({success:false,message:'Not found'});
    if (req.user.role==='trainer'&&c.createdBy.toString()!==req.user.id) return res.status(403).json({success:false,message:'Unauthorized'});
    const e=c.enrollments.find(e=>e.userId.toString()===userId); if(!e) return res.status(404).json({success:false,message:'Enrollment not found'});
    const qr=e.quizResults.find(r=>r.lessonId===lessonId); if(!qr) return res.status(404).json({success:false,message:'Quiz not found'});
    qr.appeal.status=status; qr.appeal.comment=comment; qr.appeal.reviewedBy=req.user.id; qr.appeal.reviewedAt=new Date();
    await c.save(); res.json({success:true,data:qr.appeal});
  } catch(e){ res.status(500).json({success:false,message:e.message}); }
});

router.post('/:id/assessment/:lessonId/submit', protect, authorize('learner'), async (req,res) => {
  try {
    const { submissionFile } = req.body; const lid=req.params.lessonId;
    if (!submissionFile) return res.status(400).json({success:false,message:'Provide submission file'});
    const c=await Course.findById(req.params.id); if(!c) return res.status(404).json({success:false,message:'Not found'});
    const e=c.enrollments.find(e=>e.userId.toString()===req.user.id); if(!e) return res.status(400).json({success:false,message:'Not enrolled'});
    let ar=e.assessmentResults.find(r=>r.lessonId===lid);
    if (ar) { if(ar.status!=='approved_for_resubmission') return res.status(400).json({success:false,message:'Already submitted'}); ar.submissionFile=submissionFile; ar.submissionDate=new Date(); ar.status='submitted'; }
    else e.assessmentResults.push({lessonId:lid,submissionFile,status:'submitted'});
    await c.save(); res.json({success:true,message:'Submitted'});
  } catch(e){ res.status(500).json({success:false,message:e.message}); }
});

router.put('/:id/assessment/:lessonId/grade/:userId', protect, authorize('trainer','admin','super_admin'), async (req,res) => {
  try {
    let { score,feedback } = req.body; const { id,lessonId,userId } = req.params;
    score=parseInt(score); if(isNaN(score)||score<0||score>100) return res.status(400).json({success:false,message:'Invalid score'});
    const c=await Course.findById(id); if(!c) return res.status(404).json({success:false,message:'Not found'});
    if (req.user.role==='trainer'&&c.createdBy.toString()!==req.user.id) return res.status(403).json({success:false,message:'Unauthorized'});
    const e=c.enrollments.find(e=>e.userId.toString()===userId); if(!e) return res.status(404).json({success:false,message:'Enrollment not found'});
    const ar=e.assessmentResults.find(r=>r.lessonId===lessonId); if(!ar) return res.status(404).json({success:false,message:'Submission not found'});
    if (['passed','failed'].includes(ar.status)&&(!ar.appeal||!['approved','pending'].includes(ar.appeal.status))) return res.status(400).json({success:false,message:'Already graded'});
    let tgt=null; c.modules.forEach(m=>{ const l=m.lessons.find(l=>l._id.toString()===lessonId); if(l) tgt=l; });
    const pass=(tgt?.passingPercentage||70);
    const isPassed=score>=pass;
    ar.score=score; ar.feedback=feedback; ar.isPassed=isPassed; ar.status=isPassed?'passed':'failed';
    if (ar.appeal&&['approved','pending'].includes(ar.appeal.status)) { ar.appeal.status='resolved'; ar.appeal.resolvedAt=new Date(); }
    if (isPassed&&!e.completedLessons.includes(lessonId)) {
      e.completedLessons.push(lessonId);
      const tot=c.modules.reduce((a,m)=>a+m.lessons.length,0);
      e.progress=Math.round(e.completedLessons.length/tot*100);
      if (e.progress===100) {
        e.completed=true; e.completedAt=new Date();
        try { const ex=await Certificate.findOne({user:e.userId,course:c._id}); if(!ex) await Certificate.create({certificateId:crypto.randomBytes(8).toString('hex').toUpperCase(),user:e.userId,course:c._id,issueDate:new Date(),grade:score}); } catch(ce){ console.error('Cert error:',ce.message); }
      }
    }
    await c.save(); res.json({success:true,data:ar});
  } catch(e){ res.status(500).json({success:false,message:e.message}); }
});

router.post('/:id/assessment/:lessonId/appeal', protect, authorize('learner'), async (req,res) => {
  try {
    const lid=req.params.lessonId;
    const c=await Course.findById(req.params.id); if(!c) return res.status(404).json({success:false,message:'Not found'});
    const e=c.enrollments.find(e=>e.userId.toString()===req.user.id); if(!e) return res.status(400).json({success:false,message:'Not enrolled'});
    const ar=e.assessmentResults.find(r=>r.lessonId===lid); if(!ar) return res.status(404).json({success:false,message:'Not found'});
    if (ar.status!=='failed') return res.status(400).json({success:false,message:'Can only appeal failed'});
    if (ar.appeal&&ar.appeal.status==='pending') return res.status(400).json({success:false,message:'Already pending'});
    ar.appeal={status:'pending',reason:req.body.reason,date:new Date()};
    await c.save(); res.json({success:true,data:ar.appeal});
  } catch(e){ res.status(500).json({success:false,message:e.message}); }
});

router.put('/:id/assessment/:lessonId/appeal/:userId', protect, authorize('trainer','admin','super_admin'), async (req,res) => {
  try {
    const { status,comment } = req.body; const { id,lessonId,userId } = req.params;
    const c=await Course.findById(id); if(!c) return res.status(404).json({success:false,message:'Not found'});
    if (req.user.role==='trainer'&&c.createdBy.toString()!==req.user.id) return res.status(403).json({success:false,message:'Unauthorized'});
    const e=c.enrollments.find(e=>e.userId.toString()===userId); if(!e) return res.status(404).json({success:false,message:'Not found'});
    const ar=e.assessmentResults.find(r=>r.lessonId===lessonId); if(!ar) return res.status(404).json({success:false,message:'Not found'});
    ar.appeal.status=status; ar.appeal.comment=comment; ar.appeal.reviewedBy=req.user.id; ar.appeal.reviewedAt=new Date();
    if (status==='approved') ar.status='approved_for_resubmission';
    await c.save(); res.json({success:true,data:ar.appeal});
  } catch(e){ res.status(500).json({success:false,message:e.message}); }
});

router.delete('/:id/enroll', protect, authorize('learner'), async (req,res) => {
  try {
    const c=await Course.findById(req.params.id); if(!c) return res.status(404).json({success:false,message:'Not found'});
    const idx=c.enrollments.findIndex(e=>e.userId.toString()===req.user.id);
    if (idx===-1) return res.status(400).json({success:false,message:'Not enrolled'});
    const e=c.enrollments[idx];
    if (e.completed||e.progress>=100) return res.status(400).json({success:false,message:'Cannot unenroll from completed course'});
    if (e.isMandatory) return res.status(400).json({success:false,message:'Cannot unenroll from mandatory course'});
    c.enrollments.splice(idx,1); await c.save();
    res.json({success:true,message:'Unenrolled'});
  } catch(e){ res.status(500).json({success:false,message:e.message}); }
});

module.exports = router;
COURSEOF
echo -e "${GREEN}✅ backend/routes/course.js${NC}"

# =============================================================================
# FRONTEND FILES
# =============================================================================

# ── frontend/src/utils/api.js ────────────────────────────────────────────────
cat > frontend/src/utils/api.js << 'EOF'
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
EOF
echo -e "${GREEN}✅ frontend/src/utils/api.js${NC}"

# ── frontend/src/context/AuthContext.jsx ──────────────────────────────────────
cat > frontend/src/context/AuthContext.jsx << 'EOF'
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
EOF
echo -e "${GREEN}✅ frontend/src/context/AuthContext.jsx${NC}"

# ── frontend/src/hooks/useBranding.js ─────────────────────────────────────────
cat > frontend/src/hooks/useBranding.js << 'EOF'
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
EOF
echo -e "${GREEN}✅ frontend/src/hooks/useBranding.js${NC}"

# ── frontend/Dockerfile ────────────────────────────────────────────────────────
cat > frontend/Dockerfile << 'EOF'
FROM node:20.18-alpine AS builder
WORKDIR /app
COPY package*.json ./
RUN npm install
COPY . .
RUN npm run build
FROM nginx:1.25-alpine
COPY --from=builder /app/dist /usr/share/nginx/html
COPY nginx.conf /etc/nginx/conf.d/default.conf
EXPOSE 80
HEALTHCHECK --interval=30s --timeout=10s CMD wget -qO- http://localhost/ || exit 1
CMD ["nginx", "-g", "daemon off;"]
EOF

# ── frontend/nginx.conf ───────────────────────────────────────────────────────
cat > frontend/nginx.conf << 'EOF'
server {
  listen 80;
  root /usr/share/nginx/html;
  index index.html;
  gzip on;
  gzip_types text/plain text/css application/json application/javascript text/xml;
  location ~* \.(js|css|png|jpg|jpeg|gif|ico|svg|woff|woff2)$ { expires 1y; add_header Cache-Control "public, immutable"; }
  location /api/ { proxy_pass http://backend:5000/api/; proxy_set_header Host $host; proxy_set_header X-Real-IP $remote_addr; proxy_read_timeout 90; }
  location / { try_files $uri $uri/ /index.html; }
}
EOF
echo -e "${GREEN}✅ frontend/Dockerfile + nginx.conf${NC}"

# ── frontend/.dockerignore ────────────────────────────────────────────────────
cat > frontend/.dockerignore << 'EOF'
node_modules
dist
.git
*.md
.env*.local
npm-debug.log*
EOF

# ── docker-compose.yml ────────────────────────────────────────────────────────
cat > docker-compose.yml << 'EOF'
version: '3.8'
services:
  mongodb:
    image: mongo:7.0
    container_name: lms-mongodb
    restart: unless-stopped
    ports: ["27017:27017"]
    volumes: [mongo_data:/data/db]
    environment: { MONGO_INITDB_DATABASE: lms }
    healthcheck: { test: ["CMD","mongosh","--eval","db.adminCommand('ping')"], interval: 30s, timeout: 10s, retries: 5, start_period: 40s }
  backend:
    build: { context: ./backend, dockerfile: Dockerfile }
    container_name: lms-backend
    restart: unless-stopped
    ports: ["5000:5000"]
    environment:
      MONGO_URI: mongodb://mongodb:27017/lms
      PORT: 5000
      JWT_SECRET: lms_super_secret_jwt_key_2024_change_in_production_abc123xyz789
      FRONTEND_URL: http://localhost:3000
      NODE_ENV: production
    depends_on: { mongodb: { condition: service_healthy } }
    volumes: [backend_backups:/app/backups]
    healthcheck: { test: ["CMD","wget","-qO-","http://localhost:5000/api/health"], interval: 30s, timeout: 10s, retries: 5, start_period: 30s }
  frontend:
    build: { context: ./frontend, dockerfile: Dockerfile }
    container_name: lms-frontend
    restart: unless-stopped
    ports: ["3000:80"]
    depends_on: { backend: { condition: service_healthy } }
volumes:
  mongo_data: { driver: local }
  backend_backups: { driver: local }
EOF
echo -e "${GREEN}✅ docker-compose.yml${NC}"

# ── .gitignore ────────────────────────────────────────────────────────────────
cat > .gitignore << 'EOF'
node_modules/
**/node_modules/
.env
backend/.env
dist/
**/dist/
*.log
.DS_Store
Thumbs.db
backups/
backend/backups/
coverage/
.env.local
.env*.local
EOF
echo -e "${GREEN}✅ .gitignore${NC}"

# =============================================================================
echo ""
echo -e "${GREEN}╔═══════════════════════════════════════════╗${NC}"
echo -e "${GREEN}║  ✅ All files written successfully!       ║${NC}"
echo -e "${GREEN}╚═══════════════════════════════════════════╝${NC}"
echo ""
echo -e "${YELLOW}Next steps:${NC}"
echo -e "  1. Edit ${BLUE}backend/.env${NC} — set your MONGO_URI"
echo -e "  2. ${BLUE}cd backend && npm install && npm start${NC}"
echo -e "  3. ${BLUE}cd frontend && npm install && npm run dev${NC}"
echo -e "  OR: ${BLUE}docker-compose up --build${NC}"
echo ""
echo -e "Login: ${GREEN}super_admin@lms.com${NC} / ${GREEN}ADMIN123${NC}"
