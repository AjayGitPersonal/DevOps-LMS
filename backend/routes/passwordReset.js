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
