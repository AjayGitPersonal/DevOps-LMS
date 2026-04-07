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
