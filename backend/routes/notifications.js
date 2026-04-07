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
