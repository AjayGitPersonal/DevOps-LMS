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
