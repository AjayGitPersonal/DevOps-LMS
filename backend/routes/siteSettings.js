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
