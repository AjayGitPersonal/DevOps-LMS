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
