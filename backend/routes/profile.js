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
