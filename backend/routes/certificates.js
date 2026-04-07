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
