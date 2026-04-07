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
